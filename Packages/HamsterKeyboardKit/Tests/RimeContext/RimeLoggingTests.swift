import Foundation
@testable import HamsterKit
import RimeKit
import XCTest

final class RimeLoggingTests: XCTestCase {
  func testDefaultTraitsSuppressVerboseDictionaryLogging() {
    let traits = Rime.createTraits(sharedSupportDir: "/unused", userDataDir: "/unused")
    XCTAssertGreaterThanOrEqual(traits.minLogLevel, 1)
  }

  func testNativeInitializationDoesNotCreateStandaloneLogFiles() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let suite = "NativeLogTest.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let service = LogService(fileURL: directory.appendingPathComponent("controlled.log"), defaults: defaults)
    let traits = Rime.createTraits(sharedSupportDir: directory.path, userDataDir: directory.path)
    traits.logDir = directory.path
    Rime.shared.start(traits)
    IRimeLogCapture.installHandler { severity, message in
      service.log(message, level: severity >= 2 ? .error : .warn, tag: "RIME")
    }
    defer {
      IRimeLogCapture.installHandler { severity, message in
        LogService.shared.log(message, level: severity >= 2 ? .error : .warn, tag: "RIME")
      }
    }
    Rime.shared.createSession()
    XCTAssertFalse(Rime.shared.API().runTask("disabled-log-probe"))
    XCTAssertTrue(service.entries().isEmpty)
    service.isEnabled = true
    XCTAssertFalse(Rime.shared.API().runTask("enabled-log-probe"))
    XCTAssertEqual(service.entries().filter { $0.contains("unknown deployment task: enabled-log-probe") }.count, 1)
    service.isEnabled = false
    XCTAssertFalse(Rime.shared.API().runTask("disabled-again-log-probe"))
    XCTAssertFalse(service.exportText().contains("disabled-again-log-probe"))
    Rime.shared.shutdown()

    let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    XCTAssertFalse(files.contains { $0.hasPrefix("rime.Hamster.") }, "Native log files: \(files)")
  }
}
