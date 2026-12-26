@testable import HamsterKeyboardKit

import XCTest

@MainActor
final class RimeContextCalculatorTests: XCTestCase {
  func testCalculatorCandidateShowsEqualsPrefix() {
    let context = RimeContext()
    context.documentContextBeforeInput = { "1+1" }

    context.checkCalculator()

    let candidate = context.suggestions.first
    XCTAssertEqual(candidate?.text, "=2")
    XCTAssertEqual(candidate?.title, "=2")
    XCTAssertEqual(candidate?.subtitle, nil)
  }

  func testSelectingCalculatorCandidateKeepsFormulaBeforeInput() {
    let context = RimeContext()
    context.documentContextBeforeInput = { "1+1" }
    context.checkCalculator()

    context.selectCandidate(index: 0)

    XCTAssertEqual(context.commitText, "=2")
    XCTAssertEqual(context.pendingCommitDeleteCount, 0)
  }
}
