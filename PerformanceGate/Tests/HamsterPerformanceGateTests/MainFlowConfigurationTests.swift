import Foundation
import HamsterKit
import XCTest

final class MainFlowConfigurationTests: XCTestCase {
  func testHostAndKeyboardIdentifiersMatchSharedConstants() throws {
    XCTAssertEqual(HamsterConstants.appBundleID, "com.desgemini.guru")
    XCTAssertEqual(HamsterConstants.keyboardBundleID, "\(HamsterConstants.appBundleID).keyboard")
    XCTAssertEqual(HamsterConstants.appGroupName, "group.com.desgemini.guru")

    let hostEntitlements = try plistDictionary(at: "Hamster/Hamster.entitlements")
    let keyboardEntitlements = try plistDictionary(at: "HamsterKeyboard/HamsterKeyboard.entitlements")

    XCTAssertTrue(
      stringArray(hostEntitlements["com.apple.security.application-groups"]).contains(HamsterConstants.appGroupName),
      "Host app must use the same App Group as HamsterConstants."
    )
    XCTAssertTrue(
      stringArray(keyboardEntitlements["com.apple.security.application-groups"]).contains(HamsterConstants.appGroupName),
      "Keyboard extension must use the same App Group as HamsterConstants."
    )
    XCTAssertTrue(
      stringArray(hostEntitlements["com.apple.developer.icloud-container-identifiers"]).contains(HamsterConstants.iCloudID),
      "Host iCloud entitlement must match HamsterConstants.iCloudID."
    )
  }

  func testKeyboardExtensionPlistDeclaresSystemKeyboardService() throws {
    let keyboardPlist = try plistDictionary(at: "HamsterKeyboard/Info.plist")
    let extensionConfig = try XCTUnwrap(keyboardPlist["NSExtension"] as? [String: Any])
    let attributes = try XCTUnwrap(extensionConfig["NSExtensionAttributes"] as? [String: Any])

    XCTAssertEqual(extensionConfig["NSExtensionPointIdentifier"] as? String, "com.apple.keyboard-service")
    XCTAssertEqual(extensionConfig["NSExtensionPrincipalClass"] as? String, "$(PRODUCT_MODULE_NAME).HamsterKeyboardInputViewController")
    XCTAssertEqual(attributes["PrimaryLanguage"] as? String, "zh-Hans")
    XCTAssertEqual(attributes["RequestsOpenAccess"] as? Bool, true)
  }

  func testHostPlistKeepsAppURLScheme() throws {
    let hostPlist = try plistDictionary(at: "Hamster/Info.plist")
    let urlTypes = try XCTUnwrap(hostPlist["CFBundleURLTypes"] as? [[String: Any]])
    let schemes = urlTypes.flatMap { stringArray($0["CFBundleURLSchemes"]) }

    XCTAssertTrue(schemes.contains("hamster"), "Host app must keep the hamster:// scheme for internal navigation.")
  }

  func testRimeResourceArchivesExistForFirstLaunch() throws {
    try assertResourceArchiveExists("Resources/SharedSupport/\(HamsterConstants.inputSchemaZipFile)")
    try assertResourceArchiveExists("Resources/SharedSupport/\(HamsterConstants.userDataZipFile)")
  }

  func testRequiredRimeXCFrameworksSupportSimulatorAndDevice() throws {
    let requiredFrameworks = [
      "boost_atomic",
      "boost_filesystem",
      "boost_locale",
      "boost_regex",
      "boost_system",
      "libglog",
      "libleveldb",
      "libmarisa",
      "libopencc",
      "librime",
      "librimeLua",
      "libyaml-cpp",
    ]

    for name in requiredFrameworks {
      let info = try plistDictionary(at: "Frameworks/\(name).xcframework/Info.plist")
      let libraries = try XCTUnwrap(info["AvailableLibraries"] as? [[String: Any]], "\(name) has no AvailableLibraries")
      XCTAssertTrue(
        libraries.contains(where: { isIOSDeviceLibrary($0) }),
        "\(name).xcframework must include an iOS device slice."
      )
      XCTAssertTrue(
        libraries.contains(where: { isIOSSimulatorLibrary($0) }),
        "\(name).xcframework must include an iOS simulator slice."
      )

      for library in libraries {
        let identifier = try XCTUnwrap(library["LibraryIdentifier"] as? String)
        let path = try XCTUnwrap(library["LibraryPath"] as? String)
        XCTAssertTrue(
          fileExists("Frameworks/\(name).xcframework/\(identifier)/\(path)"),
          "\(name).xcframework has a missing library path for \(identifier)."
        )
      }
    }
  }

  func testProjectSupportsSimulatorAndDeviceBuilds() throws {
    let project = try stringContents(at: "Hamster.xcodeproj/project.pbxproj")

    XCTAssertTrue(project.contains("SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";"))
    XCTAssertTrue(project.contains("PRODUCT_BUNDLE_IDENTIFIER = \(HamsterConstants.appBundleID);"))
    XCTAssertTrue(project.contains("PRODUCT_BUNDLE_IDENTIFIER = \(HamsterConstants.keyboardBundleID);"))
    XCTAssertTrue(project.contains("DEVELOPMENT_TEAM = 2E5A2Y6BLT;"))
  }

  func testHeavyRuntimeFeaturesAreDisabledByDefault() {
    XCTAssertFalse(HamsterConstants.isFuzzyKeyCorrectionCandidatesEnabled)
    XCTAssertFalse(HamsterConstants.isKeyboardStartupCollectionWorkEnabled)
    XCTAssertFalse(HamsterConstants.isTypingCorrectionCollectionEnabled)
    XCTAssertFalse(HamsterConstants.isTypingCorrectionCollectionEnabledByDefault)
    XCTAssertFalse(HamsterConstants.isAdaptiveTouchPolygonsEnabled)

    TypingCorrectionService.shared.isEnabled = true
    XCTAssertFalse(TypingCorrectionService.shared.isEnabled)
  }

  func testLegacyWhiteSelectedStateIsFeatureGatedOnByDefault() throws {
    XCTAssertTrue(HamsterConstants.isWhiteSelectedStateEnabled)

    let appearance = try stringContents(at: "Packages/HamsterKeyboardKit/Sources/KeyboardKit/Appearance/StandardKeyboardAppearance.swift")
    XCTAssertTrue(
      appearance.contains("HamsterConstants.isWhiteSelectedStateEnabled ? .white"),
      "Legacy white selected-state code must stay behind HamsterConstants.isWhiteSelectedStateEnabled."
    )
  }

  func testGURUDateDeletionAlsoClearsCorrectionRecords() throws {
    let viewModel = try stringContents(at: "Packages/HamsteriOS/Sources/ViewModel/GURU/GURUViewModel.swift")
    XCTAssertTrue(
      viewModel.contains("private func deleteLocalRecords(for date: Date)"),
      "GURU date deletion should go through one shared local-record cleanup path."
    )
    XCTAssertTrue(
      viewModel.contains("service.deleteEntries(for: date)"),
      "Deleting a GURU date should remove the input/clipboard daily file."
    )
    XCTAssertTrue(
      viewModel.contains("correctionService.deleteEntries(for: date)"),
      "Deleting a GURU date should also remove same-day typing-correction records so a 0-count date row is not left behind."
    )
    XCTAssertTrue(
      viewModel.contains("service.entries(for: date).count + correctionService.entries(for: date).count"),
      "GURU date rows should count both input/clipboard records and typing-correction records."
    )
  }

  private func assertResourceArchiveExists(_ relativePath: String) throws {
    let url = try repositoryRoot().appendingPathComponent(relativePath)
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "\(relativePath) is missing.")
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    XCTAssertGreaterThan(size, 1024, "\(relativePath) is unexpectedly small.")
  }

  private func isIOSDeviceLibrary(_ library: [String: Any]) -> Bool {
    library["SupportedPlatform"] as? String == "ios"
      && library["SupportedPlatformVariant"] == nil
      && stringArray(library["SupportedArchitectures"]).contains("arm64")
  }

  private func isIOSSimulatorLibrary(_ library: [String: Any]) -> Bool {
    library["SupportedPlatform"] as? String == "ios"
      && library["SupportedPlatformVariant"] as? String == "simulator"
      && stringArray(library["SupportedArchitectures"]).contains("arm64")
  }

  private func plistDictionary(at relativePath: String) throws -> [String: Any] {
    let data = try Data(contentsOf: repositoryRoot().appendingPathComponent(relativePath))
    let value = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    return try XCTUnwrap(value as? [String: Any], "\(relativePath) is not a dictionary plist.")
  }

  private func stringContents(at relativePath: String) throws -> String {
    try String(contentsOf: repositoryRoot().appendingPathComponent(relativePath), encoding: .utf8)
  }

  private func fileExists(_ relativePath: String) -> Bool {
    guard let root = try? repositoryRoot() else { return false }
    return FileManager.default.fileExists(atPath: root.appendingPathComponent(relativePath).path)
  }

  private func stringArray(_ value: Any?) -> [String] {
    value as? [String] ?? []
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
