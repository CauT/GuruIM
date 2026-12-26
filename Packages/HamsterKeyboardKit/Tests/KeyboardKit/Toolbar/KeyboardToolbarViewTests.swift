@testable import HamsterKeyboardKit

import XCTest

@MainActor
final class KeyboardToolbarViewTests: XCTestCase {
  func testSourceAppPickerCanShowImmediatelyOnKeyboardOpen() {
    let fixture = makeToolbar()
    fixture.toolbar.frame = CGRect(x: 0, y: 0, width: 420, height: 55)

    fixture.keyboardContext.defaultClipboardSourceApp = "微信"
    fixture.keyboardContext.shouldShowClipboardSourceConfirmPrompt = true
    fixture.keyboardContext.isClipboardSourceEditorVisible = true
    drainMainQueue()
    fixture.toolbar.layoutIfNeeded()

    XCTAssertFalse(fixture.toolbar.clipboardConfirmView.isHidden)
    XCTAssertTrue(fixture.toolbar.candidateBarView.isHidden)
    XCTAssertTrue(fixture.toolbar.commonFunctionBar.isHidden)
    XCTAssertEqual(fixture.toolbar.clipboardConfirmLabel.text, "上次默认:微信")
  }

  func testCandidateBarUsesFullWidthWithoutSourceAppButton() {
    let fixture = makeToolbar()
    fixture.toolbar.frame = CGRect(x: 0, y: 0, width: 420, height: 55)

    fixture.rimeContext.userInputKey = "ni"
    drainMainQueue()
    fixture.toolbar.layoutIfNeeded()

    XCTAssertTrue(fixture.toolbar.commonFunctionBar.isHidden)
    XCTAssertFalse(fixture.toolbar.candidateBarView.isHidden)
    XCTAssertEqual(fixture.toolbar.candidateBarView.frame.minX, 0, accuracy: 0.5)
  }

  func testSourceAppPickerHidesWhenComposingStarts() {
    let fixture = makeToolbar()
    fixture.toolbar.frame = CGRect(x: 0, y: 0, width: 420, height: 55)

    fixture.keyboardContext.defaultClipboardSourceApp = "微信"
    fixture.keyboardContext.shouldShowClipboardSourceConfirmPrompt = true
    fixture.keyboardContext.isClipboardSourceEditorVisible = true
    fixture.rimeContext.userInputKey = "ni"
    drainMainQueue()

    XCTAssertTrue(fixture.toolbar.clipboardConfirmView.isHidden)
    XCTAssertFalse(fixture.toolbar.candidateBarView.isHidden)
    XCTAssertTrue(fixture.toolbar.commonFunctionBar.isHidden)
    XCTAssertFalse(fixture.keyboardContext.isClipboardSourceEditorVisible)
    XCTAssertFalse(fixture.keyboardContext.shouldShowClipboardSourceConfirmPrompt)
    XCTAssertTrue(fixture.keyboardContext.didDismissClipboardSourcePromptInSession)
  }

  func testSourceAppSelectionStoresSelectedAppAndClosesPicker() {
    let fixture = makeToolbar()
    fixture.toolbar.frame = CGRect(x: 0, y: 0, width: 420, height: 55)

    fixture.keyboardContext.shouldShowClipboardSourceConfirmPrompt = true
    fixture.keyboardContext.isClipboardSourceEditorVisible = true
    drainMainQueue()

    let wechatButton = fixture.toolbar.clipboardAppOptionsStackView.arrangedSubviews
      .compactMap { $0 as? UIButton }
      .first { $0.title(for: .normal) == "微" }
    XCTAssertNotNil(wechatButton)

    fixture.toolbar.clipboardAppOptionTapped(wechatButton!)
    drainMainQueue()

    XCTAssertEqual(fixture.keyboardContext.confirmedClipboardSourceApp, "微信")
    XCTAssertEqual(fixture.keyboardContext.defaultClipboardSourceApp, "微信")
    XCTAssertFalse(fixture.keyboardContext.isClipboardSourceEditorVisible)
    XCTAssertFalse(fixture.keyboardContext.shouldShowClipboardSourceConfirmPrompt)
    XCTAssertTrue(fixture.toolbar.clipboardConfirmView.isHidden)
  }

  private func makeToolbar(
    toolbarConfiguration: KeyboardToolbarConfiguration = KeyboardToolbarConfiguration(
      enableToolbar: true,
      heightOfToolbar: 55,
      displaySourceAppButton: true,
      displayKeyboardDismissButton: false,
      heightOfCodingArea: 15,
      swipePaging: true
    )
  ) -> (toolbar: KeyboardToolbarView, keyboardContext: KeyboardContext, rimeContext: RimeContext) {
    let keyboardContext = KeyboardContext()
    keyboardContext.hamsterConfiguration = HamsterConfiguration(
      toolbar: toolbarConfiguration
    )
    let rimeContext = RimeContext()
    let appearance = StandardKeyboardAppearance(keyboardContext: keyboardContext)
    let toolbar = KeyboardToolbarView(
      appearance: appearance,
      actionHandler: .preview,
      keyboardContext: keyboardContext,
      rimeContext: rimeContext
    )
    return (toolbar, keyboardContext, rimeContext)
  }

  private func drainMainQueue() {
    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
  }
}
