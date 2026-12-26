import XCTest

@testable import HamsterKeyboardKit

final class KeyboardLayoutConfigurationTests: XCTestCase {
  func testLarge420PointPhoneUsesLargePortraitMetrics() {
    let config = KeyboardLayoutConfiguration.standard(
      forDevice: .phone,
      screenSize: CGSize(width: 420, height: 912),
      orientation: .portrait
    )

    XCTAssertEqual(config.rowHeight, 56)
    XCTAssertEqual(config.buttonInsets.top, 5.5)
    XCTAssertEqual(config.buttonInsets.bottom, 5.5)
  }

  func testLarge420PointPhoneUsesExistingLargeLandscapeMetrics() {
    let config = KeyboardLayoutConfiguration.standard(
      forDevice: .phone,
      screenSize: CGSize(width: 912, height: 420),
      orientation: .landscape
    )

    XCTAssertEqual(config.rowHeight, 40)
    XCTAssertEqual(config.buttonInsets.top, 4)
    XCTAssertEqual(config.buttonInsets.bottom, 4)
  }

  func testExisting428PointLargePhoneStillUsesLargeMetrics() {
    let config = KeyboardLayoutConfiguration.standard(
      forDevice: .phone,
      screenSize: CGSize(width: 428, height: 926),
      orientation: .portrait
    )

    XCTAssertEqual(config.rowHeight, 56)
  }

  func testNormalPhoneKeepsStandardPortraitMetrics() {
    let config = KeyboardLayoutConfiguration.standard(
      forDevice: .phone,
      screenSize: CGSize(width: 390, height: 844),
      orientation: .portrait
    )

    XCTAssertEqual(config.rowHeight, 54)
    XCTAssertEqual(config.buttonInsets.top, 6)
    XCTAssertEqual(config.buttonInsets.bottom, 6)
  }
}
