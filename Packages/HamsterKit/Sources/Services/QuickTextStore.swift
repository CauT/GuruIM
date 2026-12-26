//
//  QuickTextStore.swift
//
//
//  Created by Codex on 2026/5/4.
//

import Foundation

public struct QuickTextEntry: Codable, Hashable, Identifiable {
  public var id: String
  public var title: String
  public var trigger: String
  public var content: String
  public var isEnabled: Bool
  public var showInCandidates: Bool
  public var allowDirectInsert: Bool
  public var createdAt: Date
  public var updatedAt: Date

  public init(
    id: String = UUID().uuidString,
    title: String,
    trigger: String,
    content: String,
    isEnabled: Bool = true,
    showInCandidates: Bool = true,
    allowDirectInsert: Bool = true,
    createdAt: Date = Date(),
    updatedAt: Date = Date()
  ) {
    self.id = id
    self.title = title
    self.trigger = trigger
    self.content = content
    self.isEnabled = isEnabled
    self.showInCandidates = showInCandidates
    self.allowDirectInsert = allowDirectInsert
    self.createdAt = createdAt
    self.updatedAt = updatedAt
  }

  public static func blankEmail() -> QuickTextEntry {
    QuickTextEntry(title: "我的邮箱", trigger: "yx", content: "")
  }
}

public final class QuickTextStore {
  public static let shared = QuickTextStore()
  public static let candidateIndex = -5

  private enum Keys {
    static let isEnabled = "quick_text_enabled_v1"
    static let entries = "quick_text_entries_v1"
  }

  private let defaults: UserDefaults
  private let lock = NSLock()
  private var cachedEntries: [QuickTextEntry] = []
  private var hasLoadedEntries = false

  public init(defaults: UserDefaults = .hamster) {
    self.defaults = defaults
  }

  public var isEnabled: Bool {
    get {
      guard defaults.object(forKey: Keys.isEnabled) != nil else { return true }
      return defaults.bool(forKey: Keys.isEnabled)
    }
    set {
      defaults.set(newValue, forKey: Keys.isEnabled)
    }
  }

  public func allEntries() -> [QuickTextEntry] {
    lock.lock()
    defer { lock.unlock() }
    loadEntriesIfNeededLocked()
    return cachedEntries
  }

  public func candidateEntries(matching trigger: String) -> [QuickTextEntry] {
    guard isEnabled else { return [] }
    let key = Self.normalizedTrigger(trigger)
    guard !key.isEmpty else { return [] }
    return allEntries().filter {
      $0.isEnabled
        && $0.showInCandidates
        && !$0.content.isEmpty
        && Self.normalizedTrigger($0.trigger) == key
    }
  }

  public func directInsertEntries() -> [QuickTextEntry] {
    guard isEnabled else { return [] }
    return allEntries().filter {
      $0.isEnabled && $0.allowDirectInsert && !$0.content.isEmpty
    }
  }

  public func entry(id: String) -> QuickTextEntry? {
    allEntries().first { $0.id == id }
  }

  public func save(_ entry: QuickTextEntry) {
    var entry = normalized(entry)
    entry.updatedAt = Date()
    lock.lock()
    loadEntriesIfNeededLocked()
    if let index = cachedEntries.firstIndex(where: { $0.id == entry.id }) {
      cachedEntries[index] = entry
    } else {
      cachedEntries.append(entry)
    }
    persistLocked()
    lock.unlock()
  }

  public func delete(id: String) {
    lock.lock()
    loadEntriesIfNeededLocked()
    cachedEntries.removeAll { $0.id == id }
    persistLocked()
    lock.unlock()
  }

  public func setEntries(_ entries: [QuickTextEntry]) {
    lock.lock()
    cachedEntries = entries.map(normalized)
    hasLoadedEntries = true
    persistLocked()
    lock.unlock()
  }

  public static func normalizedTrigger(_ trigger: String) -> String {
    trigger
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
  }
}

private extension QuickTextStore {
  func loadEntriesIfNeededLocked() {
    guard !hasLoadedEntries else { return }
    hasLoadedEntries = true
    guard let data = defaults.data(forKey: Keys.entries),
          let entries = try? JSONDecoder().decode([QuickTextEntry].self, from: data) else {
      cachedEntries = []
      return
    }
    cachedEntries = entries.map(normalized)
  }

  func persistLocked() {
    let encoder = JSONEncoder()
    guard let data = try? encoder.encode(cachedEntries) else { return }
    defaults.set(data, forKey: Keys.entries)
  }

  func normalized(_ entry: QuickTextEntry) -> QuickTextEntry {
    var entry = entry
    entry.title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
    entry.trigger = Self.normalizedTrigger(entry.trigger)
    entry.content = entry.content.trimmingCharacters(in: .whitespacesAndNewlines)
    return entry
  }
}
