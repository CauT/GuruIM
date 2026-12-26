import Foundation
@testable import HamsterKit
import XCTest

final class RecordFileTests: XCTestCase {
  func testDeleteThenAppendAndLegacyMissingNewline() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let a = UUID(), b = UUID(), c = UUID()
    let first = Data("{\"id\":\"\(a)\"}".utf8)
    let second = Data("{\"id\":\"\(b)\"}".utf8)
    let third = Data("{\"id\":\"\(c)\"}".utf8)
    try first.write(to: file)
    try RecordFile.append(second, to: file)
    XCTAssertEqual(try Data(contentsOf: file), first + Data([10]) + second + Data([10]))
    try RecordFile.delete(a, from: file)
    try RecordFile.append(third, to: file)
    XCTAssertEqual(try Data(contentsOf: file), second + Data([10]) + third + Data([10]))
    try RecordFile.delete(b, from: file)
    try RecordFile.delete(c, from: file)
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    try RecordFile.append(first, to: file)
    XCTAssertEqual(try Data(contentsOf: file), first + Data([10]))
  }

  func testRepeatedBackupKeepsExistingRecordsAndRejectsMalformedInput() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let existing = Data("{\"id\":\"\(UUID())\"}".utf8)
    let new = Data("{\"id\":\"\(UUID())\"}".utf8)
    try existing.write(to: file)
    try RecordFile.merge(new, into: file)
    try RecordFile.merge(new, into: file)
    XCTAssertThrowsError(try RecordFile.merge(Data("invalid".utf8), into: file))
    XCTAssertEqual(try Data(contentsOf: file), existing + Data([10]) + new + Data([10]))
  }
}
