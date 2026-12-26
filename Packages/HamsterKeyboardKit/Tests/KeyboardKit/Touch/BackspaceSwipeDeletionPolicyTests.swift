@testable import HamsterKeyboardKit

import XCTest

final class BackspaceSwipeDeletionPolicyTests: XCTestCase {
  func testClearsActiveComposingInputBeforeDocumentText() {
    XCTAssertTrue(
      BackspaceSwipeDeletionPolicy.shouldClearComposingInput("nihao")
    )
  }

  func testDoesNotClearEmptyComposingInput() {
    XCTAssertFalse(
      BackspaceSwipeDeletionPolicy.shouldClearComposingInput(" ")
    )
  }

  func testDeletesWholeAlphabeticInputBeforeCursor() {
    XCTAssertEqual(
      BackspaceSwipeDeletionPolicy.alphabeticInputDeleteCount(beforeInput: "hello"),
      5
    )
  }

  func testDeletesOnlyCurrentAlphabeticRunAfterDelimiter() {
    XCTAssertEqual(
      BackspaceSwipeDeletionPolicy.alphabeticInputDeleteCount(beforeInput: "hello world"),
      5
    )
  }

  func testDoesNotCrossChineseTextBeforeAlphabeticInput() {
    XCTAssertEqual(
      BackspaceSwipeDeletionPolicy.alphabeticInputDeleteCount(beforeInput: "你好abc"),
      3
    )
  }

  func testDoesNotDeleteWhenCursorIsAfterNonAlphabeticInput() {
    XCTAssertEqual(
      BackspaceSwipeDeletionPolicy.alphabeticInputDeleteCount(beforeInput: "abc123"),
      0
    )
  }
}
