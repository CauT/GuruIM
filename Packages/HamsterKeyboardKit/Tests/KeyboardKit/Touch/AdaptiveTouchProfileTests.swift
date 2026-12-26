//
//  AdaptiveTouchProfileTests.swift
//
//
//  Created by Codex on 2026/5/12.
//

@testable import HamsterKeyboardKit

import UIKit
import XCTest

final class AdaptiveTouchProfileTests: XCTestCase {
  func testRegionContainsInteriorAndBoundaryPoints() {
    let region = AdaptiveTouchKeyRegion(
      key: "a",
      row: 1,
      column: 1,
      samples: AdaptiveTouchSamples(positive: 20, negative: 4, outside: 1),
      confidence: 0.8,
      polygon: [
        AdaptiveTouchPoint(x: 0, y: 0),
        AdaptiveTouchPoint(x: 1, y: 0),
        AdaptiveTouchPoint(x: 1, y: 1),
        AdaptiveTouchPoint(x: 0, y: 1),
      ])

    let rect = CGRect(x: 10, y: 20, width: 100, height: 50)
    XCTAssertTrue(region.contains(CGPoint(x: 60, y: 45), in: rect))
    XCTAssertTrue(region.contains(CGPoint(x: 10, y: 20), in: rect))
    XCTAssertFalse(region.contains(CGPoint(x: 9, y: 45), in: rect))
  }

  func testRegionRejectsShrunkEdge() {
    let region = AdaptiveTouchKeyRegion(
      key: "i",
      row: 0,
      column: 7,
      samples: AdaptiveTouchSamples(positive: 31, negative: 6, outside: 0),
      confidence: 0.4,
      polygon: [
        AdaptiveTouchPoint(x: 0.2, y: 0),
        AdaptiveTouchPoint(x: 1, y: 0),
        AdaptiveTouchPoint(x: 1, y: 1),
        AdaptiveTouchPoint(x: 0.2, y: 1),
      ])

    let rect = CGRect(x: 100, y: 0, width: 50, height: 40)
    XCTAssertFalse(region.contains(CGPoint(x: 105, y: 20), in: rect))
    XCTAssertTrue(region.contains(CGPoint(x: 112, y: 20), in: rect))
  }

  func testProfileLookupUsesKeyRowAndColumn() {
    let region = AdaptiveTouchKeyRegion(
      key: "n",
      row: 2,
      column: 7,
      samples: AdaptiveTouchSamples(positive: 40, negative: 5, outside: 2),
      confidence: 0.5,
      polygon: [
        AdaptiveTouchPoint(x: 0, y: 0),
        AdaptiveTouchPoint(x: 1, y: 0),
        AdaptiveTouchPoint(x: 1, y: 1),
        AdaptiveTouchPoint(x: 0, y: 1),
      ])
    let profile = AdaptiveTouchProfile(keyboardType: "chinese_lowercased", keys: [region])

    XCTAssertTrue(profile.matches(keyboardTypeID: "chinese_lowercased"))
    XCTAssertNotNil(profile.region(for: "N", row: 2, column: 7))
    XCTAssertNil(profile.region(for: "n", row: 2, column: 6))
    XCTAssertNil(profile.region(for: "m", row: 2, column: 7))
  }

  func testProfileDecodesGeneratorJSON() throws {
    let json = """
    {
      "version": 1,
      "keyboardType": "chinese_lowercased",
      "layoutSignature": "sample",
      "generatedAt": "2026-05-12T00:00:00Z",
      "keys": [
        {
          "key": "g",
          "row": 1,
          "column": 5,
          "samples": { "positive": 12, "negative": 3, "outside": 1 },
          "confidence": 0.2,
          "polygon": [
            { "x": 0, "y": 0 },
            { "x": 0.95, "y": 0 },
            { "x": 0.95, "y": 1 },
            { "x": 0, "y": 1 }
          ]
        }
      ],
      "source": { "records": 10 }
    }
    """

    let data = try XCTUnwrap(json.data(using: .utf8))
    let profile = try JSONDecoder().decode(AdaptiveTouchProfile.self, from: data)

    XCTAssertEqual(profile.version, 1)
    XCTAssertEqual(profile.keyboardType, "chinese_lowercased")
    XCTAssertEqual(profile.keys.first?.samples.negative, 3)
  }
}
