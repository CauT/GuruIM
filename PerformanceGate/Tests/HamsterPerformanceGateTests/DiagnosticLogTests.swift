import Foundation
@testable import HamsterKit
import XCTest

final class DiagnosticLogTests: XCTestCase {
  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try FileManager.default.removeItem(at: directory)
  }

  func testBoundedStoreTruncatesLargeMessagesAndKeepsRecentEntries() throws {
    let url = directory.appendingPathComponent("debug_log.txt")
    let store = DiagnosticLogStore(fileURL: url)
    let now = Date()
    for index in 0..<600 {
      try store.append(String(repeating: "中", count: 10_000) + "\(index)", now: now)
    }
    let data = try Data(contentsOf: url)
    XCTAssertLessThanOrEqual(data.count, DiagnosticLogStore.maxBytes)
    XCTAssertLessThanOrEqual(store.entries(now: now).count, DiagnosticLogStore.maxLines)
    XCTAssertFalse(store.entries(now: now).isEmpty)
    XCTAssertNotNil(String(data: data, encoding: .utf8))
    try store.append("latest", now: now)
    XCTAssertTrue(store.entries(now: now).first?.hasSuffix("latest") == true)
  }

  func testExpiredEntriesDisappearEvenWhenNewLogsAreWritten() throws {
    let store = DiagnosticLogStore(fileURL: directory.appendingPathComponent("debug_log.txt"))
    let now = Date()
    try store.append("expired", now: now.addingTimeInterval(-4 * 86_400))
    try store.append("recent", now: now)
    XCTAssertEqual(store.entries(now: now).count, 1)
    XCTAssertTrue(store.entries(now: now)[0].hasSuffix("recent"))
  }

  func testSmallMessagesAreLimitedToFiveHundredLines() throws {
    let store = DiagnosticLogStore(fileURL: directory.appendingPathComponent("debug_log.txt"))
    for index in 0..<510 { try store.append("record-\(index)") }
    XCTAssertEqual(store.entries().count, 500)
    XCTAssertTrue(store.entries().first?.hasSuffix("record-509") == true)
    XCTAssertTrue(store.entries().last?.hasSuffix("record-10") == true)
  }

  func testServiceInitializationPhysicallyPrunesExpiredRecordsWhileDisabled() throws {
    let url = directory.appendingPathComponent("debug_log.txt")
    try DiagnosticLogStore(fileURL: url).append("expired", now: Date().addingTimeInterval(-4 * 86_400))
    let service = LogService(fileURL: url, defaults: nil)
    XCTAssertFalse(service.isEnabled)
    XCTAssertTrue(service.entries().isEmpty)
    XCTAssertEqual(try Data(contentsOf: url).count, 0)
  }

  func testLoggingIsOffByDefaultAndClearDiscardsQueuedMessages() throws {
    let suite = "DiagnosticLogTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let url = directory.appendingPathComponent("debug_log.txt")
    let service = LogService(fileURL: url, defaults: defaults)
    XCTAssertFalse(service.isEnabled)
    service.log("must not be written")
    XCTAssertTrue(service.entries().isEmpty)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))

    service.isEnabled = true
    service.log("enabled")
    XCTAssertTrue(service.exportText().contains("enabled"))
    for _ in 0..<100 { service.log("before clear") }
    service.clear()
    XCTAssertTrue(service.entries().isEmpty)
    service.isEnabled = false
    service.log("disabled again")
    XCTAssertTrue(service.entries().isEmpty)
    service.isEnabled = true
    service.log("after clear")
    XCTAssertTrue(service.exportText().contains("after clear"))
    XCTAssertFalse(service.exportText().contains("before clear"))
  }

  func testOversizedExistingFileIsBoundedOnNextWrite() throws {
    let url = directory.appendingPathComponent("debug_log.txt")
    try Data(repeating: 65, count: 2 * DiagnosticLogStore.maxBytes).write(to: url)
    let store = DiagnosticLogStore(fileURL: url)
    try store.append("recovered")
    XCTAssertLessThanOrEqual(try Data(contentsOf: url).count, DiagnosticLogStore.maxBytes)
    XCTAssertTrue(store.entries().first?.hasSuffix("recovered") == true)
  }

  func testLegacyCleanupOnlyRemovesRecognizedLogsWithoutFollowingSymlinks() throws {
    let keep = directory.appendingPathComponent("user.dict")
    try Data("keep".utf8).write(to: keep)
    for name in ["rime.Hamster.INFO", "rime.Hamster.localhost.mobile.log.ERROR.20261101-080000.123"] {
      try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent(name), withDestinationURL: keep)
    }
    let log = directory.appendingPathComponent("rime.Hamster.localhost.mobile.log.INFO.20261101-080000.123")
    try Data("log".utf8).write(to: log)
    let unrelated = directory.appendingPathComponent("rime.Hamster.notes.txt")
    try Data("keep".utf8).write(to: unrelated)
    try LegacyRimeLogCleanup.removeLogs(in: directory)
    XCTAssertEqual(try Data(contentsOf: keep), Data("keep".utf8))
    XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: log.path))
    XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: directory.path).contains("rime.Hamster.INFO"))
  }
}
