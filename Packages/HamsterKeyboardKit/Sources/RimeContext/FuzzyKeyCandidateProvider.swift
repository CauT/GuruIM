//
//  FuzzyKeyCandidateProvider.swift
//
//
//  Created by Codex on 2026/4/30.
//

import Foundation
import HamsterKit
import RimeKit

struct FuzzyKeyCandidateProvider {
  static let candidateIndex = -20

  private struct Variant {
    let input: String
    let score: Int
    let reason: String
  }

  private struct RankedCandidate {
    let candidate: CandidateWord
    let variant: Variant
    let score: Int
  }

  private static let substitutionMap: [Character: [(Character, Int)]] = [
    "g": [("n", 100), ("o", 58), ("i", 56), ("h", 54), ("f", 52)],
    "n": [("i", 84), ("u", 66), ("g", 60)],
    "u": [("o", 92), ("i", 78), ("g", 48)],
    "i": [("u", 88), ("a", 70), ("o", 56)],
    "a": [("i", 76), ("u", 68), ("e", 52), ("q", 48)],
    "h": [("g", 70), ("n", 50)],
    "r": [("e", 82)],
    "p": [("o", 78)],
    "f": [("d", 76)],
    "b": [("n", 70)],
    "l": [("o", 66), ("e", 50), ("k", 48)],
    "j": [("i", 58), ("u", 54), ("a", 50)],
    "c": [("z", 52)],
    "z": [("x", 52), ("a", 48)],
    "s": [("n", 50), ("x", 48)],
    "x": [("n", 50)],
    "k": [("o", 48)],
    "v": [("b", 48), ("c", 46)],
  ]
  private static let vowelKeys: Set<Character> = ["a", "e", "i", "o", "u"]
  private static let zhChShLeadingKeys: Set<Character> = ["z", "c", "s"]
  private static let posteriorNasalFinals = ["ang", "eng", "ing", "ong"]

  static func mergedCandidates(
    inputKeys: String,
    schemaId: String?,
    baseCandidates: [CandidateSuggestion],
    maxExtraCandidates: Int = 6
  ) -> [CandidateSuggestion] {
    let normalizedInput = inputKeys.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard shouldQueryFuzzyCandidates(for: normalizedInput) else { return baseCandidates }

    let baseTexts = Set(baseCandidates.map(\.text))
    let variants = generateVariants(for: normalizedInput)
    guard !variants.isEmpty else { return baseCandidates }

    var rankedByText = [String: RankedCandidate]()
    var usedVariantInputs = Set<String>()
    let candidatesByInput = Rime.shared.candidateLists(
      forInputKeys: variants.map(\.input),
      schemaId: schemaId,
      count: 5
    )
    for variant in variants {
      guard usedVariantInputs.insert(variant.input).inserted else { continue }
      let candidates = candidatesByInput[variant.input] ?? []
      for (candidateIndex, candidate) in candidates.enumerated() {
        let text = candidate.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { continue }
        guard !baseTexts.contains(text) else { continue }
        let score = variant.score - candidateIndex * 10
        let ranked = RankedCandidate(candidate: candidate, variant: variant, score: score)
        if let current = rankedByText[text] {
          if score > current.score {
            rankedByText[text] = ranked
          }
        } else {
          rankedByText[text] = ranked
        }
      }
    }

    let extraCandidates = rankedByText.values
      .sorted { lhs, rhs in
        if lhs.score == rhs.score {
          return lhs.variant.input.count < rhs.variant.input.count
        }
        return lhs.score > rhs.score
      }
      .prefix(maxExtraCandidates)
      .map { ranked in
        CandidateSuggestion(
          index: Self.candidateIndex,
          label: "纠",
          text: ranked.candidate.text,
          title: ranked.candidate.text,
          isAutocomplete: false,
          subtitle: fuzzySubtitle(for: ranked.variant, candidate: ranked.candidate),
          additionalInfo: [
            "source": "fuzzyKey",
            "input": normalizedInput,
            "correctedInput": ranked.variant.input,
            "score": ranked.score,
          ]
        )
      }

    return merge(baseCandidates: baseCandidates, extraCandidates: extraCandidates)
  }

  private static func shouldQueryFuzzyCandidates(for input: String) -> Bool {
    guard input.count <= 24 else { return false }
    let isSupportedInput = input.allSatisfy { char in
      char == "'" || (char >= "a" && char <= "z")
    }
    guard isSupportedInput else { return false }
    if input.count >= 3 { return true }
    return isShortZhChShInput(input)
  }

  private static func isShortZhChShInput(_ input: String) -> Bool {
    ["z", "c", "s", "zh", "ch", "sh"].contains(input)
  }

  private static func generateVariants(for input: String) -> [Variant] {
    let chars = Array(input)
    var variants = [Variant]()
    var seenInputs = Set<String>()

    func append(_ variantInput: String, score: Int, reason: String) {
      guard variantInput != input else { return }
      guard variantInput.count >= 2, variantInput.count <= 26 else { return }
      guard seenInputs.insert(variantInput).inserted else { return }
      variants.append(Variant(
        input: variantInput,
        score: score + posteriorNasalBoost(for: variantInput),
        reason: reason
      ))
    }

    for index in chars.indices {
      let char = chars[index]
      if char == "g", canCompleteTerminalNg(chars: chars, at: index) {
        var edited = chars
        edited.insert("n", at: index)
        append(String(edited), score: 176, reason: "补 n->ng 韵尾")
      }

      if char == "g", canCompleteSeparatedTerminalNg(chars: chars, at: index) {
        var edited = chars
        edited.remove(at: index - 1)
        edited.insert("n", at: index - 1)
        append(String(edited), score: 184, reason: "合并 *g->*ng")
      }

      if char == "n", canCompleteMissingTerminalG(chars: chars, at: index) {
        var edited = chars
        edited.insert("g", at: index + 1)
        append(String(edited), score: 138, reason: "补 g->ng 韵尾")
      }

      if zhChShLeadingKeys.contains(char),
         shouldCompleteZhChSh(chars: chars, at: index)
      {
        var edited = chars
        edited.insert("h", at: index + 1)
        append(String(edited), score: zhChShScore(chars: chars, at: index), reason: "补 h->zh/ch/sh")
      }

      if canCompleteInnerNg(chars: chars, at: index) {
        var edited = chars
        edited.insert("n", at: index + 1)
        append(String(edited), score: 150, reason: "补 n->ng 韵尾")
      }

      if input.count >= 3, let replacements = substitutionMap[char] {
        for (replacement, score) in replacements.prefix(3) {
          var edited = chars
          edited[index] = replacement
          append(String(edited), score: score, reason: "\(char)->\(replacement)")
        }
      }
    }

    return variants
      .sorted { lhs, rhs in
        if lhs.score == rhs.score {
          return lhs.input.count < rhs.input.count
        }
        return lhs.score > rhs.score
      }
      .prefix(14)
      .map { $0 }
  }

  private static func canCompleteTerminalNg(chars: [Character], at index: Int) -> Bool {
    guard chars[index] == "g", index == chars.count - 1, index > 0 else { return false }
    return chars[index - 1] != "n" && vowelKeys.contains(chars[index - 1])
  }

  private static func canCompleteSeparatedTerminalNg(chars: [Character], at index: Int) -> Bool {
    guard chars[index] == "g", index == chars.count - 1, index > 1 else { return false }
    return chars[index - 1] == "'" && vowelKeys.contains(chars[index - 2])
  }

  private static func canCompleteMissingTerminalG(chars: [Character], at index: Int) -> Bool {
    guard chars[index] == "n", index == chars.count - 1, index > 0 else { return false }
    return Set<Character>(["a", "e", "i", "o"]).contains(chars[index - 1])
  }

  private static func canCompleteInnerNg(chars: [Character], at index: Int) -> Bool {
    guard vowelKeys.contains(chars[index]),
          index < chars.count - 1,
          chars[index + 1] == "g"
    else { return false }
    return index == chars.count - 2 && (index == 0 || chars[index - 1] != "n")
  }

  private static func shouldCompleteZhChSh(chars: [Character], at index: Int) -> Bool {
    guard zhChShLeadingKeys.contains(chars[index]) else { return false }
    if index < chars.count - 1 {
      return chars[index + 1] != "h" && vowelKeys.contains(chars[index + 1])
    }
    return true
  }

  private static func zhChShScore(chars: [Character], at index: Int) -> Int {
    index == chars.count - 1 ? 108 : 126
  }

  private static func posteriorNasalBoost(for input: String) -> Int {
    posteriorNasalFinals.contains { input.range(of: $0) != nil } ? 46 : 0
  }

  private static func fuzzySubtitle(for variant: Variant, candidate: CandidateWord) -> String {
    let comment = candidate.comment.trimmingCharacters(in: .whitespacesAndNewlines)
    if comment.isEmpty {
      return "纠错 \(variant.input) \(variant.reason)"
    }
    return "纠错 \(variant.input) \(variant.reason) \(comment)"
  }

  private static func merge(
    baseCandidates: [CandidateSuggestion],
    extraCandidates: [CandidateSuggestion]
  ) -> [CandidateSuggestion] {
    guard !extraCandidates.isEmpty else { return baseCandidates }
    guard !baseCandidates.isEmpty else { return extraCandidates }

    var merged = [CandidateSuggestion]()
    merged.append(baseCandidates[0])
    merged.append(contentsOf: extraCandidates)
    merged.append(contentsOf: baseCandidates.dropFirst())
    return merged
  }
}
