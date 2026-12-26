//
//  EnglishWordFrequencyStore.swift
//

import Foundation
import HamsterKit

/// 英文词频学习：用于英文候选重排
final class EnglishWordFrequencyStore {
  static let shared = EnglishWordFrequencyStore()

  private let key = "english_word_frequency_v1"
  private let enabledKey = "english_word_learning_enabled"
  private let writeCountKey = "english_word_learning_write_count"
  private let maxEntries = 5000
  private let decayInterval = 300
  private let decayFactor = 0.96
  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private let lock = NSLock()
  private var loaded = false
  private var table: [String: Int] = [:]

  private init() {}

  func record(word: String) {
    guard isLearningEnabled else { return }
    let normalized = normalize(word)
    guard normalized.count >= 2 else { return }
    withLock {
      loadIfNeededLocked()
      table[normalized, default: 0] += 1
      let writeCount = (defaults?.integer(forKey: writeCountKey) ?? 0) + 1
      defaults?.set(writeCount, forKey: writeCountKey)
      if writeCount % decayInterval == 0 {
        applyDecayLocked()
      }
      trimIfNeededLocked()
      saveLocked()
    }
  }

  var isLearningEnabled: Bool {
    get { (defaults?.object(forKey: enabledKey) as? Bool) ?? true }
    set { defaults?.set(newValue, forKey: enabledKey) }
  }

  @discardableResult
  func toggleLearning() -> Bool {
    let next = !isLearningEnabled
    isLearningEnabled = next
    return next
  }

  func clearAll() {
    withLock {
      table.removeAll(keepingCapacity: false)
      defaults?.set(0, forKey: writeCountKey)
      saveLocked()
    }
  }

  func exportAsText() -> String {
    let snapshot = withLock {
      loadIfNeededLocked()
      return table.sorted(by: { $0.value > $1.value })
    }
    var lines: [String] = ["word\tfreq"]
    lines.append(contentsOf: snapshot.map { "\($0.key)\t\($0.value)" })
    return lines.joined(separator: "\n")
  }

  func exportToSharedSupportFile() -> URL? {
    let content = exportAsText()
    let folder = FileManager.sandboxSharedSupportDirectory
    let fileURL = folder.appendingPathComponent("english_word_freq_export.tsv")
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try content.write(to: fileURL, atomically: true, encoding: .utf8)
      return fileURL
    } catch {
      return nil
    }
  }

  func reorder(candidates: [String], typedWord: String) -> [String] {
    let normalizedTyped = normalize(typedWord)
    return candidates.sorted { lhs, rhs in
      let l = normalize(lhs)
      let r = normalize(rhs)
      let lFreq = frequency(of: l)
      let rFreq = frequency(of: r)
      if lFreq != rFreq { return lFreq > rFreq }

      // 候选前缀更贴近当前输入时优先
      let lPrefix = l.hasPrefix(normalizedTyped) ? 1 : 0
      let rPrefix = r.hasPrefix(normalizedTyped) ? 1 : 0
      if lPrefix != rPrefix { return lPrefix > rPrefix }

      return lhs < rhs
    }
  }

  private func normalize(_ word: String) -> String {
    word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  private func frequency(of word: String) -> Int {
    withLock {
      loadIfNeededLocked()
      return table[word, default: 0]
    }
  }

  @inline(__always)
  private func withLock<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  private func loadIfNeededLocked() {
    guard !loaded else { return }
    loaded = true
    guard let data = defaults?.data(forKey: key),
          let decoded = try? JSONDecoder().decode([String: Int].self, from: data)
    else { return }
    table = decoded
  }

  private func trimIfNeededLocked() {
    guard table.count > maxEntries else { return }
    table = Dictionary(uniqueKeysWithValues: table.sorted(by: { $0.value > $1.value }).prefix(maxEntries).map { ($0.key, $0.value) })
  }

  private func applyDecayLocked() {
    for (word, freq) in table {
      let decayed = Int((Double(freq) * decayFactor).rounded(.down))
      if decayed <= 0 {
        table.removeValue(forKey: word)
      } else {
        table[word] = decayed
      }
    }
  }

  private func saveLocked() {
    guard let data = try? JSONEncoder().encode(table) else { return }
    defaults?.set(data, forKey: key)
  }
}
