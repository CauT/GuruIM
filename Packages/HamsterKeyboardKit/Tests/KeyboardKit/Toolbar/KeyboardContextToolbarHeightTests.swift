import XCTest

@testable import HamsterKeyboardKit

final class KeyboardContextToolbarHeightTests: XCTestCase {
  func testToolbarHeightDefaultsToReferenceHeight() {
    let context = KeyboardContext()

    XCTAssertEqual(context.heightOfToolbar, 56)
  }

  func testExplicitToolbarHeightOverridesDefault() {
    let context = KeyboardContext()
    context.hamsterConfiguration = HamsterConfiguration(
      toolbar: KeyboardToolbarConfiguration(heightOfToolbar: 50)
    )

    XCTAssertEqual(context.heightOfToolbar, 50)
  }
}
