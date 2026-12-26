//
//  KeyboardTouchView+AdaptiveTouch.swift
//
//
//  Created by Codex on 2026/5/12.
//

import Foundation
import HamsterKit
import UIKit

struct AdaptiveTouchPoint: Codable, Hashable {
  var x: Double
  var y: Double

  init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }
}

struct AdaptiveTouchSamples: Codable, Equatable {
  var positive: Int
  var negative: Int
  var outside: Int

  init(positive: Int, negative: Int, outside: Int) {
    self.positive = positive
    self.negative = negative
    self.outside = outside
  }
}

struct AdaptiveTouchKeyRegion: Codable, Equatable {
  var key: String
  var row: Int
  var column: Int
  var samples: AdaptiveTouchSamples
  var confidence: Double
  var polygon: [AdaptiveTouchPoint]

  init(
    key: String,
    row: Int,
    column: Int,
    samples: AdaptiveTouchSamples,
    confidence: Double,
    polygon: [AdaptiveTouchPoint])
  {
    self.key = key
    self.row = row
    self.column = column
    self.samples = samples
    self.confidence = confidence
    self.polygon = polygon
  }

  func contains(_ point: CGPoint, in rect: CGRect) -> Bool {
    guard rect.width > 0, rect.height > 0 else { return false }
    let normalized = AdaptiveTouchPoint(
      x: Double((point.x - rect.minX) / rect.width),
      y: Double((point.y - rect.minY) / rect.height))
    return contains(normalized)
  }

  func contains(_ point: AdaptiveTouchPoint) -> Bool {
    guard polygon.count >= 3 else { return false }
    return Self.contains(point, in: polygon)
  }

  private static func contains(_ point: AdaptiveTouchPoint, in polygon: [AdaptiveTouchPoint]) -> Bool {
    let epsilon = 0.000_001
    var isInside = false
    var previousIndex = polygon.count - 1

    for index in polygon.indices {
      let current = polygon[index]
      let previous = polygon[previousIndex]

      if isPoint(point, onSegmentFrom: previous, to: current, epsilon: epsilon) {
        return true
      }

      if (current.y > point.y) != (previous.y > point.y) {
        let intersectionX = (previous.x - current.x) * (point.y - current.y) / (previous.y - current.y) + current.x
        if point.x <= intersectionX + epsilon {
          isInside.toggle()
        }
      }

      previousIndex = index
    }

    return isInside
  }

  private static func isPoint(
    _ point: AdaptiveTouchPoint,
    onSegmentFrom start: AdaptiveTouchPoint,
    to end: AdaptiveTouchPoint,
    epsilon: Double) -> Bool
  {
    let cross = (point.y - start.y) * (end.x - start.x) - (point.x - start.x) * (end.y - start.y)
    guard abs(cross) <= epsilon else { return false }

    let dot = (point.x - start.x) * (end.x - start.x) + (point.y - start.y) * (end.y - start.y)
    guard dot >= -epsilon else { return false }

    let squaredLength = pow(end.x - start.x, 2) + pow(end.y - start.y, 2)
    return dot <= squaredLength + epsilon
  }
}

struct AdaptiveTouchProfile: Codable, Equatable {
  var version: Int
  var keyboardType: String
  var layoutSignature: String?
  var generatedAt: String?
  var keys: [AdaptiveTouchKeyRegion]

  init(
    version: Int = 1,
    keyboardType: String,
    layoutSignature: String? = nil,
    generatedAt: String? = nil,
    keys: [AdaptiveTouchKeyRegion])
  {
    self.version = version
    self.keyboardType = keyboardType
    self.layoutSignature = layoutSignature
    self.generatedAt = generatedAt
    self.keys = keys
  }

  func matches(keyboardTypeID: String) -> Bool {
    keyboardType == keyboardTypeID
  }

  func region(for key: String, row: Int, column: Int) -> AdaptiveTouchKeyRegion? {
    let normalizedKey = key.lowercased()
    return keys.first {
      $0.row == row &&
        $0.column == column &&
        $0.key.lowercased() == normalizedKey
    }
  }
}

final class AdaptiveTouchProfileStore {
  static let shared = AdaptiveTouchProfileStore()

  private let fileManager: FileManager
  private let profileURLProvider: () -> URL?
  private let decoder = JSONDecoder()
  private var didLoad = false
  private var cachedProfile: AdaptiveTouchProfile?

  init(
    fileManager: FileManager = .default,
    profileURLProvider: @escaping () -> URL? = AdaptiveTouchProfileStore.defaultProfileURL)
  {
    self.fileManager = fileManager
    self.profileURLProvider = profileURLProvider
  }

  func profile(keyboardTypeID: String) -> AdaptiveTouchProfile? {
    guard HamsterConstants.isAdaptiveTouchPolygonsEnabled else { return nil }
    if !didLoad {
      cachedProfile = loadProfile()
      didLoad = true
    }
    guard let cachedProfile, cachedProfile.version == 1 else { return nil }
    guard cachedProfile.matches(keyboardTypeID: keyboardTypeID) else { return nil }
    return cachedProfile
  }

  func resetForTesting() {
    didLoad = false
    cachedProfile = nil
  }

  private func loadProfile() -> AdaptiveTouchProfile? {
    guard let url = profileURLProvider(), fileManager.fileExists(atPath: url.path) else { return nil }
    guard
      let data = try? Data(contentsOf: url),
      let profile = try? decoder.decode(AdaptiveTouchProfile.self, from: data)
    else { return nil }
    return profile
  }

  private static func defaultProfileURL() -> URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)?
      .appendingPathComponent("InputSchema", isDirectory: true)
      .appendingPathComponent(HamsterConstants.rimeUserPathName, isDirectory: true)
      .appendingPathComponent("adaptive_touch_profile.json")
  }
}

extension KeyboardTouchView {
  func adaptiveTouchProfile() -> AdaptiveTouchProfile? {
    guard HamsterConstants.isAdaptiveTouchPolygonsEnabled else { return nil }
    guard
      let keyboardTypeID = subviews
        .compactMap({ ($0 as? KeyboardButton)?.keyboardContext.keyboardType.id })
        .first
    else { return nil }
    return AdaptiveTouchProfileStore.shared.profile(keyboardTypeID: keyboardTypeID)
  }

  func findAdaptiveTouchView(_ point: CGPoint, profile: AdaptiveTouchProfile?) -> UIView? {
    guard let profile else { return nil }

    var closest: (KeyboardButton, CGFloat)?
    for anyView in subviews {
      guard let button = anyView as? KeyboardButton else { continue }
      guard let region = button.adaptiveTouchRegion(in: profile) else { continue }
      let rect = button.adaptiveTouchVisibleRect(in: self)
      guard region.contains(point, in: rect) else { continue }

      let distance = rect.centerDistanceSquared(to: point)
      if let currentClosest = closest {
        if distance < currentClosest.1 {
          closest = (button, distance)
        }
      } else {
        closest = (button, distance)
      }
    }

    return closest?.0
  }
}

extension KeyboardButton {
  func adaptiveTouchContains(_ point: CGPoint, in owner: UIView, profile: AdaptiveTouchProfile) -> Bool? {
    guard let region = adaptiveTouchRegion(in: profile) else { return nil }
    return region.contains(point, in: adaptiveTouchVisibleRect(in: owner))
  }

  func adaptiveTouchRegion(in profile: AdaptiveTouchProfile) -> AdaptiveTouchKeyRegion? {
    guard !isSpacer else { return nil }
    guard let key = adaptiveTouchProfileKey else { return nil }
    return profile.region(for: key, row: row, column: column)
  }

  func adaptiveTouchVisibleRect(in owner: UIView) -> CGRect {
    let contentRect = buttonContentView.frame
    guard contentRect.width > 0, contentRect.height > 0 else { return frame }
    return convert(contentRect, to: owner)
  }

  var adaptiveTouchProfileKey: String? {
    switch item.action {
    case .backspace:
      return "backspace"
    case .character(let text), .characterOfDark(let text):
      return text
    case .symbol(let symbol), .symbolOfDark(let symbol), .chineseNineGrid(let symbol):
      return symbol.char
    case .cleanSpellingArea:
      return "cleanSpellingArea"
    case .delimiter:
      return "delimiter"
    default:
      return nil
    }
  }
}

private extension CGRect {
  func centerDistanceSquared(to point: CGPoint) -> CGFloat {
    let dx = midX - point.x
    let dy = midY - point.y
    return dx * dx + dy * dy
  }
}
