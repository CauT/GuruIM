import Foundation

/// Used on LogService's serial utility queue. No file stays open between calls.
final class DiagnosticLogStore {
  static let maxBytes = 256 * 1024
  static let maxLines = 500
  static let maxMessageBytes = 4096
  static let retention: TimeInterval = 3 * 86_400

  private let fileURL: URL
  private let formatter = ISO8601DateFormatter()

  init(fileURL: URL) {
    self.fileURL = fileURL
  }

  func append(_ message: String, now: Date = Date()) throws {
    var lines = retainedLines(now: now)
    let bounded = String(decoding: message.utf8.prefix(Self.maxMessageBytes), as: UTF8.self)
      .replacingOccurrences(of: "\n", with: " ")
      .replacingOccurrences(of: "\r", with: " ")
    lines.append("[\(formatter.string(from: now))] \(bounded)")
    try write(lines)
  }

  private func write(_ records: [String]) throws {
    let lines = Array(records.suffix(Self.maxLines))
    var bytes = lines.reduce(0) { $0 + $1.utf8.count + 1 }
    var start = 0
    while bytes > Self.maxBytes, start < lines.count {
      bytes -= lines[start].utf8.count + 1
      start += 1
    }
    let output = start == lines.count ? "" : lines.dropFirst(start).joined(separator: "\n") + "\n"
    try Data(output.utf8).write(to: fileURL, options: .atomic)
  }

  func entries(now: Date = Date()) -> [String] {
    Array(retainedLines(now: now).reversed())
  }

  func clear() throws {
    try Data().write(to: fileURL, options: .atomic)
  }

  func prune(now: Date = Date()) throws {
    guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
    try write(retainedLines(now: now))
  }

  private func retainedLines(now: Date) -> [String] {
    guard let file = try? FileHandle(forReadingFrom: fileURL) else { return [] }
    defer { try? file.close() }
    guard let size = try? file.seekToEnd() else { return [] }
    let offset = size > UInt64(Self.maxBytes) ? size - UInt64(Self.maxBytes) : 0
    do {
      try file.seek(toOffset: offset)
      let data = try file.read(upToCount: Self.maxBytes) ?? Data()
      var lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
      if offset > 0, !lines.isEmpty { lines.removeFirst() }
      let cutoff = "[\(formatter.string(from: now.addingTimeInterval(-Self.retention)))]"
      return Array(lines.filter { line in
        // Old MM-dd records have no year and cannot satisfy a retention bound.
        guard line.count >= 22, line.first == "[", line.dropFirst(21).first == "]" else { return false }
        return String(line.prefix(22)) >= cutoff
      }.suffix(Self.maxLines))
    } catch {
      return []
    }
  }
}

enum LegacyRimeLogCleanup {
  static func removeLogs(in directory: URL) throws {
    let pattern = "^rime[.]Hamster[.](INFO|WARNING|ERROR|FATAL|localhost[.]mobile[.]log[.](INFO|WARNING|ERROR|FATAL)[.][0-9]{8}-[0-9]{6}[.][0-9]+)$"
    let regex = try NSRegularExpression(pattern: pattern)
    var enumerationError: Error?
    guard let files = FileManager.default.enumerator(
      at: directory,
      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
      options: [.skipsSubdirectoryDescendants],
      errorHandler: { _, error in enumerationError = error; return false }
    ) else { return }
    // Thousands of legacy files must not accumulate autoreleased URLs/metadata
    // in the keyboard extension's constrained memory budget.
    while try autoreleasepool(invoking: {
      guard let url = files.nextObject() as? URL else { return false }
      let name = url.lastPathComponent
      guard regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil else { return true }
      let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
      if values.isSymbolicLink == true || values.isDirectory != true {
        try FileManager.default.removeItem(at: url)
      }
      return true
    }) {
      // Enumeration and per-file allocations are drained inside the pool.
    }
    if let error = enumerationError { throw error }
  }
}
