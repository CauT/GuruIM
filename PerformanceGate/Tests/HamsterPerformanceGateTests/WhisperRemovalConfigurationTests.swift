import Foundation
import XCTest

final class WhisperRemovalConfigurationTests: XCTestCase {
  func testWhisperRuntimeAndModelsAreRemoved() throws {
    let package = try stringContents(at: "Packages/HamsteriOS/Package.swift")
    let resolved = try stringContents(at: "Packages/HamsteriOS/Package.resolved")

    XCTAssertFalse(package.contains("SwiftWhisper"))
    XCTAssertFalse(resolved.lowercased().contains("swiftwhisper"))
    XCTAssertFalse(fileExists("Packages/HamsteriOS/Sources/Model/Whisper/WhisperDictationService.swift"))
    XCTAssertFalse(fileExists("Packages/HamsterKit/Sources/Services/WhisperDictationBridge.swift"))
    XCTAssertFalse(fileExists("Packages/HamsteriOS/Sources/Resources/Whisper"))

    let runtimeFiles = [
      "Hamster/SceneDelegate.swift",
      "Packages/HamsterKit/Sources/Constants/HamsterConstants.swift",
      "Packages/HamsteriOS/Sources/ViewModel/Keyboard/KeyboardSettingsViewModel.swift",
      "Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift",
      "Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardContext.swift",
      "Packages/HamsterKeyboardKit/Sources/View/KeyboardToolbarView.swift",
      "Packages/HamsterKeyboardKit/Sources/View/KeyboardButton/KeyboardButton+Touch.swift",
      "Packages/HamsterKeyboardKit/Sources/View/KeyboardButton/ButtonContentView/SpaceContentView.swift",
    ]
    for path in runtimeFiles {
      XCTAssertFalse(try stringContents(at: path).lowercased().contains("whisper"), "\(path) still contains Whisper runtime code.")
    }
  }

  func testHostAppNoLongerRequestsDictationCapabilities() throws {
    let plist = try plistDictionary(at: "Hamster/Info.plist")

    XCTAssertNil(plist["NSMicrophoneUsageDescription"])
    XCTAssertNil(plist["NSSpeechRecognitionUsageDescription"])
    XCTAssertFalse((plist["UIBackgroundModes"] as? [String] ?? []).contains("audio"))
  }

  func testWhisperEntryPointsAreRemovedAndSpaceDragIsRestored() throws {
    let controller = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/Controller/KeyboardController.swift")
    let inputController = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift")
    let actions = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/KeyboardKit/Actions/KeyboardAction+Actions.swift")
    let actionHandler = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/KeyboardKit/Actions/StandardKeyboardActionHandler.swift")
    let buttonTouch = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/View/KeyboardButton/KeyboardButton+Touch.swift")
    let toolbarSettings = try stringContents(at: "Packages/HamsteriOS/Sources/UILayer/Keyboard/SubViews/Toolbar/ToolbarSettingsViewController.swift")

    XCTAssertFalse(controller.contains("func performDictation()"))
    XCTAssertFalse(inputController.contains("func performDictation()"))
    XCTAssertFalse(actions.contains("performDictation()"))
    let keyboardKit = "Packages/HamsterKeyboardKit/Sources/KeyboardKit"
    for file in ["Actions/KeyboardAction.swift", "Images/KeyboardImageReader.swift", "Keyboard/KeyboardContext.swift"] {
      XCTAssertFalse(try stringContents(at: "\(keyboardKit)/\(file)").lowercased().contains("dictation"), file)
    }
    XCTAssertFalse(inputController.contains("guruCaptureExternalInputIfNeeded"))
    XCTAssertFalse(inputController.contains("guruLooksLikeVoiceInput"))
    XCTAssertFalse(try stringContents(at: "Packages/HamsterKit/Sources/Services/GURUPrivacyService.swift")
      .contains("isVoiceDetectionDebugEnabled"))
    XCTAssertFalse(toolbarSettings.contains("候选栏与语音"))
    XCTAssertTrue(actionHandler.contains("case .longPress:\n      isSpaceDragGestureActive = true"))
    XCTAssertTrue(buttonTouch.contains("shouldApplyReleaseAction = shouldApplyReleaseAction && item.action != .space"))
  }

  private func stringContents(at relativePath: String) throws -> String {
    try String(contentsOf: repositoryRoot().appendingPathComponent(relativePath), encoding: .utf8)
  }

  private func plistDictionary(at relativePath: String) throws -> [String: Any] {
    let data = try Data(contentsOf: repositoryRoot().appendingPathComponent(relativePath))
    let value = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    return try XCTUnwrap(value as? [String: Any])
  }

  private func fileExists(_ relativePath: String) -> Bool {
    guard let root = try? repositoryRoot() else { return false }
    return FileManager.default.fileExists(atPath: root.appendingPathComponent(relativePath).path)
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
