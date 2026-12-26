import Foundation
import XCTest

final class KeyboardGeometryConfigurationTests: XCTestCase {
  func testBundledToolbarHeightMatchesWeChatReference() throws {
    let configuration = try stringContents(at: "Resources/SharedSupport/hamster.yaml")

    XCTAssertTrue(
      configuration.contains("heightOfToolbar: 56"),
      "The bundled toolbar height must remain aligned with the 56pt reference geometry."
    )
  }

  func testToolbarFallbacksMatchBundledDefault() throws {
    let context = try stringContents(
      at: "Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardContext.swift"
    )
    let settings = try stringContents(
      at: "Packages/HamsteriOS/Sources/ViewModel/Keyboard/KeyboardSettingsViewModel.swift"
    )

    XCTAssertTrue(context.contains("heightOfToolbar ?? 56"))
    XCTAssertTrue(settings.contains("heightOfToolbar ?? 56"))
  }

  private func stringContents(at relativePath: String) throws -> String {
    try String(contentsOf: repositoryRoot().appendingPathComponent(relativePath), encoding: .utf8)
  }

  private func repositoryRoot(file: StaticString = #filePath, line: UInt = #line) throws -> URL {
    var url = URL(fileURLWithPath: #filePath)
    while url.path != "/" {
      if FileManager.default.fileExists(atPath: url.appendingPathComponent("Hamster.xcodeproj").path) {
        return url
      }
      url.deleteLastPathComponent()
    }
    XCTFail("Unable to locate repository root from \(#filePath)", file: file, line: line)
    throw CocoaError(.fileNoSuchFile)
  }
}
