//
//  CandidateNegativeFeedbackStore.swift
//
//
//  Created by Codex on 2026/5/4.
//

import Foundation
import HamsterKit

final class CandidateNegativeFeedbackStore {
  static let shared = CandidateNegativeFeedbackStore()

  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName) ?? .standard
  private let storageKey = "candidate_negative_feedback_v1"
  private let writeQueue = DispatchQueue(label: "com.desgemini.candidateNegativeFeedback.write", qos: .utility)
  private let lock = NSLock()
  private let maxPenalty = 12

  private var loaded = false
  private var penalties: [String: Int] = [:]

  private init() {}

  var hasFeedback: Bool {
    loadIfNeeded()
    return withLock { !penalties.isEmpty }
  }

  func record(schemaId: String?, inputKeys: String, candidateText: String) -> Bool {
    guard let key = makeKey(schemaId: schemaId, inputKeys: inputKeys, candidateText: candidateText) else { return false }
    loadIfNeeded()

    let snapshot: [String: Int] = withLock {
      penalties[key] = min(maxPenalty, penalties[key, default: 0] + 1)
      return penalties
    }
    save(snapshot)
    return true
  }

  func penalties(schemaId: String?, inputKeys: String, candidateTexts: [String]) -> [String: Int] {
    loadIfNeeded()
    guard !candidateTexts.isEmpty else { return [:] }

    return withLock {
      var result = [String: Int]()
      for text in candidateTexts {
        guard let key = makeKey(schemaId: schemaId, inputKeys: inputKeys, candidateText: text),
              let penalty = penalties[key],
              penalty > 0
        else { continue }
        result[text] = penalty
      }
      return result
    }
  }
}

private extension CandidateNegativeFeedbackStore {
  func loadIfNeeded() {
    let shouldLoad: Bool = withLock {
      guard !loaded else { return false }
      loaded = true
      return true
    }
    guard shouldLoad else { return }
    guard let data = defaults.data(forKey: storageKey),
          let decoded = try? JSONDecoder().decode([String: Int].self, from: data)
    else { return }
    withLock {
      penalties = decoded
    }
  }

  func save(_ snapshot: [String: Int]) {
    writeQueue.async { [defaults, storageKey] in
      guard let data = try? JSONEncoder().encode(snapshot) else { return }
      defaults.set(data, forKey: storageKey)
    }
  }

  func makeKey(schemaId: String?, inputKeys: String, candidateText: String) -> String? {
    let schema = schemaId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
      ? schemaId!.trimmingCharacters(in: .whitespacesAndNewlines)
      : "_"
    let input = inputKeys.trimmingCharacters(in: .whitespacesAndNewlines)
    let text = candidateText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !input.isEmpty, !text.isEmpty else { return nil }
    return "\(schema.count):\(schema)|\(input.count):\(input)|\(text.count):\(text)"
  }

  @inline(__always)
  func withLock<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }
}
