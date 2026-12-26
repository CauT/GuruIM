@testable import HamsterKeyboardKit

import XCTest

@MainActor
final class RimeContextAssociationCandidateDeletionTests: XCTestCase {
  func testDeletingCapturedAssociationCandidateDoesNotRemoveSameTextFromDifferentQuery() {
    let context = RimeContext()
    let capturedCandidate = context.associationCandidateSuggestion(query: "旧上屏", offset: 0, word: "明天")
    let visibleCandidate = context.associationCandidateSuggestion(query: "当前上屏", offset: 0, word: "明天")
    context.lastCommittedText = "当前上屏"
    context.suggestions = [visibleCandidate]

    XCTAssertTrue(context.deleteCandidate(capturedCandidate))

    XCTAssertEqual(context.suggestions.map(\.id), [visibleCandidate.id])
  }

  func testDeletingVisibleAssociationCandidateRemovesOnlyMatchingQueryCandidate() {
    let context = RimeContext()
    let candidateToDelete = context.associationCandidateSuggestion(query: "当前上屏", offset: 0, word: "明天")
    let candidateToKeep = context.associationCandidateSuggestion(query: "当前上屏", offset: 1, word: "后天")
    let sameTextDifferentQuery = context.associationCandidateSuggestion(query: "另一个上屏", offset: 0, word: "明天")
    context.lastCommittedText = "当前上屏"
    context.suggestions = [candidateToDelete, candidateToKeep, sameTextDifferentQuery]

    XCTAssertTrue(context.deleteCandidate(candidateToDelete))

    XCTAssertEqual(context.suggestions.map(\.id), [candidateToKeep.id, sameTextDifferentQuery.id])
  }

  func testAssociationNegativeFeedbackUsesCandidateQuery() {
    let context = RimeContext()
    let candidate = context.associationCandidateSuggestion(query: "长按时的上屏词", offset: 0, word: "明天")
    context.lastCommittedText = "当前上屏词"

    XCTAssertEqual(context.negativeFeedbackInputKeys(for: candidate), "长按时的上屏词")
  }

  func testAssociationCandidatesDoNotRequestRimeNextPageWithoutComposition() {
    let context = RimeContext()
    let candidate = context.associationCandidateSuggestion(query: "当前上屏", offset: 0, word: "明天")
    context.userInputKey = ""
    context.suggestions = [candidate]

    context.nextPage()

    XCTAssertEqual(context.suggestions.map(\.id), [candidate.id])
    XCTAssertEqual(context.pageIndex, 0)
  }

  func testRimeCandidateDeletionRequiresVisibleCandidate() {
    let context = RimeContext()
    let candidate = rimeCandidate(index: 1, text: "自造词", inputKeys: "zizaoci")
    context.suggestions = []

    XCTAssertFalse(context.isCurrentRimeCandidate(candidate, currentInputKeys: "zizaoci") { _ in "自造词" })
  }

  func testRimeCandidateDeletionRequiresSameInputKeys() {
    let context = RimeContext()
    let candidate = rimeCandidate(index: 1, text: "自造词", inputKeys: "zizaoci")
    context.suggestions = [candidate]

    XCTAssertFalse(context.isCurrentRimeCandidate(candidate, currentInputKeys: "qita") { _ in "自造词" })
  }

  func testRimeCandidateDeletionRequiresIndexTextMatch() {
    let context = RimeContext()
    let candidate = rimeCandidate(index: 1, text: "自造词", inputKeys: "zizaoci")
    context.suggestions = [candidate]

    XCTAssertFalse(context.isCurrentRimeCandidate(candidate, currentInputKeys: "zizaoci") { _ in "别的词" })
  }

  func testRimeCandidateDeletionAcceptsVisibleMatchingCandidate() {
    let context = RimeContext()
    let candidate = rimeCandidate(index: 1, text: "自造词", inputKeys: "zizaoci")
    context.suggestions = [candidate]

    XCTAssertTrue(context.isCurrentRimeCandidate(candidate, currentInputKeys: "zizaoci") { _ in "自造词" })
  }

  private func rimeCandidate(index: Int, text: String, inputKeys: String) -> CandidateSuggestion {
    CandidateSuggestion(
      index: index,
      label: "\(index + 1)",
      text: text,
      title: text,
      additionalInfo: [RimeContext.rimeInputKeysAdditionalInfoKey: inputKeys]
    )
  }
}
