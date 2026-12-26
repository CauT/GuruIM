@testable import HamsterKeyboardKit

import Foundation
import HamsterKit
import XCTest

final class EnglishSuggestionPolicyTests: XCTestCase {
  func testEnglishSuggestionsAreEnabledByDefaultOnlyForAlphabeticKeyboard() {
    XCTAssertTrue(EnglishSuggestionPolicy.isEnabled(for: .alphabetic(.lowercased)))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(for: .chinese(.lowercased)))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(for: .chineseNineGrid))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(for: .chineseNumeric))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(for: .chineseSymbolic))
  }

  func testChineseKeyboardEnglishSuggestionsFollowSetting() {
    XCTAssertTrue(EnglishSuggestionPolicy.isEnabled(
      for: .chinese(.lowercased),
      allowChineseKeyboard: true
    ))
    XCTAssertTrue(EnglishSuggestionPolicy.isEnabled(
      for: .chineseNineGrid,
      allowChineseKeyboard: true
    ))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(
      for: .chineseNumeric,
      allowChineseKeyboard: true
    ))
    XCTAssertFalse(EnglishSuggestionPolicy.isEnabled(
      for: .chineseSymbolic,
      allowChineseKeyboard: true
    ))
  }

  func testGeneratedEnglishSuggestionClassifierDoesNotMatchRimeOrQuickTextCandidates() {
    XCTAssertTrue(EnglishSuggestionPolicy.isGeneratedEnglishSuggestion(
      CandidateSuggestion(
        index: EnglishSuggestionPolicy.completionCandidateIndex,
        label: "1",
        text: "hello"
      )
    ))
    XCTAssertTrue(EnglishSuggestionPolicy.isGeneratedEnglishSuggestion(
      CandidateSuggestion(
        index: EnglishSuggestionPolicy.codeSnippetCandidateIndex,
        label: "S",
        text: "func "
      )
    ))
    XCTAssertFalse(EnglishSuggestionPolicy.isGeneratedEnglishSuggestion(
      CandidateSuggestion(index: 0, label: "1", text: "你好")
    ))
    XCTAssertFalse(EnglishSuggestionPolicy.isGeneratedEnglishSuggestion(
      CandidateSuggestion(index: QuickTextStore.candidateIndex, label: "快", text: "常用短语")
    ))
  }

  func testEnglishCompletionCandidateIsLimitedToOneAndInsertedAtThirdPosition() {
    let baseCandidates = [
      CandidateSuggestion(index: 0, label: "1", text: "你好"),
      CandidateSuggestion(index: 1, label: "2", text: "你们"),
      CandidateSuggestion(index: 2, label: "3", text: "你"),
    ]
    let completions = [
      CandidateSuggestion(index: EnglishSuggestionPolicy.completionCandidateIndex, label: "1", text: "hello"),
      CandidateSuggestion(index: EnglishSuggestionPolicy.completionCandidateIndex, label: "2", text: "help"),
    ]

    let merged = EnglishSuggestionPolicy.insertCompletionCandidates(completions, into: baseCandidates)

    XCTAssertEqual(merged.map(\.text), ["你好", "你们", "hello", "你"])
    XCTAssertEqual(merged.filter { $0.index == EnglishSuggestionPolicy.completionCandidateIndex }.map(\.text), ["hello"])
    XCTAssertEqual(merged[2].label, "3")
    XCTAssertFalse(merged[2].isAutocomplete)
  }

  func testEnglishCompletionCandidateIsNotInsertedWhenThirdPositionIsUnavailable() {
    let baseCandidates = [
      CandidateSuggestion(index: 0, label: "1", text: "你好"),
    ]
    let completions = [
      CandidateSuggestion(index: EnglishSuggestionPolicy.completionCandidateIndex, label: "1", text: "hello"),
    ]

    let merged = EnglishSuggestionPolicy.insertCompletionCandidates(completions, into: baseCandidates)

    XCTAssertEqual(merged.map(\.text), ["你好"])
    XCTAssertFalse(merged.contains { $0.index == EnglishSuggestionPolicy.completionCandidateIndex })
  }

  func testEnglishCompletionCandidateIsNotInsertedIntoEmptyCandidateList() {
    let completions = [
      CandidateSuggestion(index: EnglishSuggestionPolicy.completionCandidateIndex, label: "1", text: "air"),
    ]

    let merged = EnglishSuggestionPolicy.insertCompletionCandidates(completions, into: [])

    XCTAssertTrue(merged.isEmpty)
  }

  func testExistingEnglishCandidatesAreRemovedBeforeCompletionInsertion() {
    let baseCandidates = [
      CandidateSuggestion(index: 0, label: "1", text: "air"),
      CandidateSuggestion(index: 1, label: "2", text: "爱"),
      CandidateSuggestion(index: 2, label: "3", text: "哎"),
    ]
    let filtered = EnglishSuggestionPolicy.removingEnglishCandidates(
      from: baseCandidates,
      matching: "air"
    )
    let completions = [
      CandidateSuggestion(index: EnglishSuggestionPolicy.completionCandidateIndex, label: "1", text: "air"),
    ]

    let merged = EnglishSuggestionPolicy.insertCompletionCandidates(completions, into: filtered)

    XCTAssertEqual(filtered.map(\.text), ["爱", "哎"])
    XCTAssertEqual(merged.map(\.text), ["爱", "哎", "air"])
    XCTAssertEqual(merged[2].index, EnglishSuggestionPolicy.completionCandidateIndex)
  }

  func testExistingEnglishPrefixCandidatesAreRemovedBeforeCompletionInsertion() {
    let baseCandidates = [
      CandidateSuggestion(index: 0, label: "1", text: "airport"),
      CandidateSuggestion(index: 1, label: "2", text: "爱"),
      CandidateSuggestion(index: 2, label: "3", text: "矮"),
    ]

    let filtered = EnglishSuggestionPolicy.removingEnglishCandidates(
      from: baseCandidates,
      matching: "air"
    )

    XCTAssertEqual(filtered.map(\.text), ["爱", "矮"])
  }

  func testKeyboardConfigurationPersistsChineseEnglishSuggestionSetting() throws {
    let configuration = KeyboardConfiguration(enableEnglishSuggestionsOnChineseKeyboard: true)

    let data = try PropertyListEncoder().encode(configuration)
    let decoded = try PropertyListDecoder().decode(KeyboardConfiguration.self, from: data)

    XCTAssertEqual(decoded.enableEnglishSuggestionsOnChineseKeyboard, true)
  }
}
