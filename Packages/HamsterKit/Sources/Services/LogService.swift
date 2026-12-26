import Foundation

public final class LogService {
  public static let shared = LogService()
  private let enabledKey = "debug_log_enabled"

  public enum Level: String {
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"
  }

  private let writeQueue = DispatchQueue(label: "com.desgemini.log", qos: .utility)
  private let pendingWrites = DispatchSemaphore(value: 64)
  private let defaults: UserDefaults?
  private let store: DiagnosticLogStore?
  private let generationLock = NSLock()
  private var generation = 0

  private convenience init() {
    let url = FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)?
      .appendingPathComponent("debug_log.txt")
    self.init(fileURL: url, defaults: UserDefaults(suiteName: HamsterConstants.appGroupName))
  }

  init(fileURL: URL?, defaults: UserDefaults?) {
    self.defaults = defaults
    store = fileURL.map(DiagnosticLogStore.init)
    writeQueue.async { [store] in try? store?.prune() }
  }

  public var isEnabled: Bool {
    get { defaults?.bool(forKey: enabledKey) ?? false }
    set {
      defaults?.set(newValue, forKey: enabledKey)
      if !newValue { invalidatePendingWrites() }
    }
  }

  public func log(_ message: String, level: Level = .info, tag: String = "") {
    guard isEnabled, pendingWrites.wait(timeout: .now()) == .success else { return }
    let generation = currentGeneration()
    let bounded = String(decoding: message.utf8.prefix(DiagnosticLogStore.maxMessageBytes), as: UTF8.self)
    let boundedTag = String(tag.prefix(64))
    writeQueue.async { [self] in
      defer { pendingWrites.signal() }
      guard isEnabled, generation == currentGeneration() else { return }
      let prefix = boundedTag.isEmpty ? "" : "[\(boundedTag)] "
      try? store?.append("[\(level.rawValue)] \(prefix)\(bounded)")
    }
  }

  public func entries() -> [String] {
    writeQueue.sync { store?.entries() ?? [] }
  }

  public func exportText() -> String {
    entries().reversed().joined(separator: "\n")
  }

  public func clear(completion: (() -> Void)? = nil) {
    invalidatePendingWrites()
    writeQueue.async { [self] in
      try? store?.clear()
      if let completion { DispatchQueue.main.async(execute: completion) }
    }
  }

  /// Called once at RIME setup, never per key. The host cannot access the
  /// keyboard extension's old private tmp directory.
  public func cleanLegacyRimeLogs() {
    let directory = FileManager.default.temporaryDirectory
    let marker = directory.appendingPathComponent(".guru-rime-log-cleanup-v1")
    DispatchQueue.global(qos: .utility).async {
      guard !FileManager.default.fileExists(atPath: marker.path) else { return }
      do {
        try LegacyRimeLogCleanup.removeLogs(in: directory)
        try Data().write(to: marker, options: .atomic)
      } catch {
        // A partial cleanup is retried when the next process starts.
        self.log("Legacy RIME log cleanup failed: \(error.localizedDescription)", level: .warn, tag: "Storage")
      }
    }
  }

  private func currentGeneration() -> Int {
    generationLock.lock()
    defer { generationLock.unlock() }
    return generation
  }

  private func invalidatePendingWrites() {
    generationLock.lock()
    generation &+= 1
    generationLock.unlock()
  }
}
