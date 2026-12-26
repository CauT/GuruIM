import Foundation

public struct TypingCorrectionPoint: Codable, Hashable {
  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }
}

public struct TypingCorrectionKeyTap: Codable, Hashable {
  public var timestamp: Date
  public var key: String
  public var label: String
  public var action: String
  public var row: Int
  public var column: Int
  public var localX: Double
  public var localY: Double
  public var keyboardX: Double
  public var keyboardY: Double
  public var normalizedX: Double
  public var normalizedY: Double
  public var keyRectX: Double
  public var keyRectY: Double
  public var keyRectWidth: Double
  public var keyRectHeight: Double

  public init(
    timestamp: Date = Date(),
    key: String,
    label: String,
    action: String,
    row: Int,
    column: Int,
    localX: Double,
    localY: Double,
    keyboardX: Double,
    keyboardY: Double,
    normalizedX: Double,
    normalizedY: Double,
    keyRectX: Double,
    keyRectY: Double,
    keyRectWidth: Double,
    keyRectHeight: Double
  ) {
    self.timestamp = timestamp
    self.key = key
    self.label = label
    self.action = action
    self.row = row
    self.column = column
    self.localX = localX
    self.localY = localY
    self.keyboardX = keyboardX
    self.keyboardY = keyboardY
    self.normalizedX = normalizedX
    self.normalizedY = normalizedY
    self.keyRectX = keyRectX
    self.keyRectY = keyRectY
    self.keyRectWidth = keyRectWidth
    self.keyRectHeight = keyRectHeight
  }
}

public struct TypingCorrectionRecord: Codable, Identifiable {
  public var id: UUID
  public var timestamp: Date
  public var durationMs: Int
  public var appContext: String
  public var keyboardType: String
  public var inputSchemaId: String?
  public var composingTextBeforeSelection: String
  public var selectedCandidateText: String
  public var selectedCandidateIndex: Int
  public var deleteCount: Int
  public var retypeCount: Int
  public var operationTrace: [String]
  public var keyTapTrace: [TypingCorrectionKeyTap]?

  public init(
    id: UUID = UUID(),
    timestamp: Date = Date(),
    durationMs: Int,
    appContext: String,
    keyboardType: String,
    inputSchemaId: String?,
    composingTextBeforeSelection: String,
    selectedCandidateText: String,
    selectedCandidateIndex: Int,
    deleteCount: Int,
    retypeCount: Int,
    operationTrace: [String],
    keyTapTrace: [TypingCorrectionKeyTap] = []
  ) {
    self.id = id
    self.timestamp = timestamp
    self.durationMs = durationMs
    self.appContext = appContext
    self.keyboardType = keyboardType
    self.inputSchemaId = inputSchemaId
    self.composingTextBeforeSelection = composingTextBeforeSelection
    self.selectedCandidateText = selectedCandidateText
    self.selectedCandidateIndex = selectedCandidateIndex
    self.deleteCount = deleteCount
    self.retypeCount = retypeCount
    self.operationTrace = operationTrace
    self.keyTapTrace = keyTapTrace
  }
}

public struct TypingWrongKeyStat: Identifiable, Hashable {
  public var id: String { String(key) }
  public let key: Character
  public let count: Int
  public let affectedRecordCount: Int

  public init(key: Character, count: Int, affectedRecordCount: Int) {
    self.key = key
    self.count = count
    self.affectedRecordCount = affectedRecordCount
  }
}

public final class TypingCorrectionService {
  public static let shared = TypingCorrectionService()

  private let fileManager = FileManager.default
  private let writeQueue = DispatchQueue(label: "com.desgemini.corrections.write", qos: .utility)
  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private let enabledKey = "typing_correction_csv_enabled"
  private let encoder: JSONEncoder
  private let decoder: JSONDecoder

  private init() {
    encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    createDirectoryIfNeeded()
  }

  private var appGroupURL: URL? {
    fileManager.containerURL(forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)
  }

  public var baseURL: URL? {
    appGroupURL?.appendingPathComponent("TypingCorrections", isDirectory: true)
  }

  public var isEnabled: Bool {
    get {
      guard HamsterConstants.isTypingCorrectionCollectionEnabled else { return false }
      guard let stored = defaults?.object(forKey: enabledKey) else {
        return HamsterConstants.isTypingCorrectionCollectionEnabledByDefault
      }
      return (stored as? Bool) ?? HamsterConstants.isTypingCorrectionCollectionEnabledByDefault
    }
    set {
      defaults?.set(newValue, forKey: enabledKey)
    }
  }

  public func save(_ record: TypingCorrectionRecord) {
    guard HamsterConstants.isTypingCorrectionCollectionEnabled else { return }
    guard isEnabled else { return }
    writeQueue.async { [weak self] in
      self?.write(record)
    }
  }

  public func availableDates() -> [Date] {
    guard let baseURL else { return [] }
    return (try? fileManager.contentsOfDirectory(atPath: baseURL.path))?
      .compactMap { filename -> Date? in
        let name = (filename as NSString).deletingPathExtension
        return GURUDataService.dateFormatter.date(from: name)
      }
      .sorted(by: >) ?? []
  }

  public func entries(for date: Date) -> [TypingCorrectionRecord] {
    guard
      let url = dailyFileURL(for: date),
      fileManager.fileExists(atPath: url.path),
      let content = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }

    return content
      .components(separatedBy: "\n")
      .compactMap { line -> TypingCorrectionRecord? in
        guard !line.isEmpty, let data = line.data(using: .utf8) else { return nil }
        return try? decoder.decode(TypingCorrectionRecord.self, from: data)
      }
  }

  public func totalCount() -> Int {
    availableDates().reduce(0) { $0 + entries(for: $1).count }
  }

  public func highFrequencyWrongKeys(
    focusKeys: [Character] = ["g", "a", "n", "u", "i", "h"],
    limit: Int = 6
  ) -> [TypingWrongKeyStat] {
    let normalizedFocusKeys = focusKeys.map { Character(String($0).lowercased()) }
    let focusKeySet = Set(normalizedFocusKeys)
    let order = Dictionary(uniqueKeysWithValues: normalizedFocusKeys.enumerated().map { ($0.element, $0.offset) })
    var counts = Dictionary(uniqueKeysWithValues: normalizedFocusKeys.map { ($0, 0) })
    var affectedRecordCounts = Dictionary(uniqueKeysWithValues: normalizedFocusKeys.map { ($0, 0) })

    for date in availableDates() {
      for entry in entries(for: date) {
        let deletedKeys = deletedFocusKeys(in: entry.operationTrace, focusKeys: focusKeySet)
        guard !deletedKeys.isEmpty else { continue }
        var touchedKeys = Set<Character>()
        for key in deletedKeys {
          counts[key, default: 0] += 1
          touchedKeys.insert(key)
        }
        for key in touchedKeys {
          affectedRecordCounts[key, default: 0] += 1
        }
      }
    }

    return normalizedFocusKeys
      .map {
        TypingWrongKeyStat(
          key: $0,
          count: counts[$0, default: 0],
          affectedRecordCount: affectedRecordCounts[$0, default: 0]
        )
      }
      .sorted { lhs, rhs in
        if lhs.count == rhs.count {
          return (order[lhs.key] ?? 0) < (order[rhs.key] ?? 0)
        }
        return lhs.count > rhs.count
      }
      .prefix(limit)
      .map { $0 }
  }

  public func highFrequencyWrongKeySummary(
    focusKeys: [Character] = ["g", "a", "n", "u", "i", "h"]
  ) -> String {
    let stats = highFrequencyWrongKeys(focusKeys: focusKeys, limit: focusKeys.count)
    guard stats.contains(where: { $0.count > 0 }) else {
      return "暂无数据（重点：g/a/n/u/i/h）"
    }
    return stats
      .map { "\($0.key) \($0.count)" }
      .joined(separator: " · ")
  }

  public func localStorageSize() -> Int64 {
    guard let baseURL else { return 0 }
    let urls = (try? fileManager.contentsOfDirectory(
      at: baseURL, includingPropertiesForKeys: [.fileSizeKey])) ?? []
    return urls.reduce(0) { sum, url in
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      return sum + Int64(size)
    }
  }

  public func exportCSV(dates: [Date]) -> String {
    var lines = [String]()
    lines.append("timestamp,duration_ms,app_context,keyboard_type,input_schema,selected_candidate,selected_index,composing_before,delete_count,retype_count,operation_trace,key_tap_trace,key_touch_polygons")

    let sortedDates = dates.sorted()
    let iso = ISO8601DateFormatter()

    for date in sortedDates {
      for entry in entries(for: date) {
        lines.append([
          csvEscape(iso.string(from: entry.timestamp)),
          "\(entry.durationMs)",
          csvEscape(entry.appContext),
          csvEscape(entry.keyboardType),
          csvEscape(entry.inputSchemaId ?? ""),
          csvEscape(entry.selectedCandidateText),
          "\(entry.selectedCandidateIndex)",
          csvEscape(entry.composingTextBeforeSelection),
          "\(entry.deleteCount)",
          "\(entry.retypeCount)",
          csvEscape(entry.operationTrace.joined(separator: " | ")),
          csvEscape(jsonString(for: entry.keyTapTrace ?? [])),
          csvEscape(jsonString(for: keyTouchPolygons(from: entry.keyTapTrace ?? []))),
        ].joined(separator: ","))
      }
    }
    return lines.joined(separator: "\n")
  }

  public func clearAll() {
    writeQueue.async { [weak self] in
      guard let self, let baseURL = self.baseURL else { return }
      try? self.fileManager.removeItem(at: baseURL)
      self.createDirectoryIfNeeded()
    }
  }

  public func deleteEntries(for date: Date) {
    writeQueue.sync { [weak self] in
      guard let self, let url = self.dailyFileURL(for: date) else { return }
      try? self.fileManager.removeItem(at: url)
    }
  }

  public func deleteAllEntries() {
    availableDates().forEach { deleteEntries(for: $0) }
  }

  private func write(_ record: TypingCorrectionRecord) {
    guard let url = dailyFileURL(for: record.timestamp) else { return }
    do {
      let data = try encoder.encode(record)
      guard var line = String(data: data, encoding: .utf8) else { return }
      line += "\n"
      if fileManager.fileExists(atPath: url.path) {
        let handle = try FileHandle(forWritingTo: url)
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        handle.closeFile()
      } else {
        try line.write(to: url, atomically: false, encoding: .utf8)
      }
    } catch {}
  }

  private func dailyFileURL(for date: Date) -> URL? {
    let filename = GURUDataService.dateFormatter.string(from: date) + ".jsonl"
    return baseURL?.appendingPathComponent(filename)
  }

  private func createDirectoryIfNeeded() {
    guard let baseURL else { return }
    try? fileManager.createDirectory(at: baseURL, withIntermediateDirectories: true)
  }

  private func deletedFocusKeys(in operationTrace: [String], focusKeys: Set<Character>) -> [Character] {
    let composingTexts = operationTrace.compactMap { traceLine -> String? in
      guard let separatorIndex = traceLine.firstIndex(of: ":") else { return nil }
      return String(traceLine[traceLine.index(after: separatorIndex)...])
    }
    guard composingTexts.count >= 2 else { return [] }

    var deletedKeys = [Character]()
    for index in composingTexts.indices.dropFirst() {
      let previous = composingTexts[composingTexts.index(before: index)]
      let current = composingTexts[index]
      guard current.count < previous.count else { continue }
      deletedKeys.append(contentsOf: removedCharacters(from: previous, to: current).filter { focusKeys.contains($0) })
    }
    return deletedKeys
  }

  private func removedCharacters(from previous: String, to current: String) -> [Character] {
    let previousChars = Array(previous.lowercased())
    let currentChars = Array(current.lowercased())
    guard previousChars != currentChars else { return [] }

    let sharedPrefix = zip(previousChars, currentChars).prefix { $0 == $1 }.count
    var sharedSuffix = 0
    while previousChars.count - sharedSuffix > sharedPrefix,
          currentChars.count - sharedSuffix > sharedPrefix,
          previousChars[previousChars.count - 1 - sharedSuffix] == currentChars[currentChars.count - 1 - sharedSuffix] {
      sharedSuffix += 1
    }

    let removedStart = sharedPrefix
    let removedEnd = max(removedStart, previousChars.count - sharedSuffix)
    guard removedStart < removedEnd else { return [] }
    return Array(previousChars[removedStart..<removedEnd])
  }

  private struct KeyTouchPolygon: Codable {
    let key: String
    let label: String
    let row: Int
    let column: Int
    let points: [TypingCorrectionPoint]
  }

  private func keyTouchPolygons(from taps: [TypingCorrectionKeyTap]) -> [KeyTouchPolygon] {
    let grouped = Dictionary(grouping: taps) { "\($0.key)|\($0.row)|\($0.column)" }
    return grouped.values.map { group in
      let first = group[0]
      let rectPoints = [
        TypingCorrectionPoint(x: first.keyRectX, y: first.keyRectY),
        TypingCorrectionPoint(x: first.keyRectX + first.keyRectWidth, y: first.keyRectY),
        TypingCorrectionPoint(x: first.keyRectX + first.keyRectWidth, y: first.keyRectY + first.keyRectHeight),
        TypingCorrectionPoint(x: first.keyRectX, y: first.keyRectY + first.keyRectHeight),
      ]
      let touchPoints = group.map { TypingCorrectionPoint(x: $0.keyboardX, y: $0.keyboardY) }
      return KeyTouchPolygon(
        key: first.key,
        label: first.label,
        row: first.row,
        column: first.column,
        points: convexHull(points: rectPoints + touchPoints)
      )
    }
    .sorted { lhs, rhs in
      if lhs.row == rhs.row {
        return lhs.column < rhs.column
      }
      return lhs.row < rhs.row
    }
  }

  private func convexHull(points: [TypingCorrectionPoint]) -> [TypingCorrectionPoint] {
    let uniquePoints = Array(Set(points)).sorted {
      if $0.x == $1.x {
        return $0.y < $1.y
      }
      return $0.x < $1.x
    }
    guard uniquePoints.count > 2 else { return uniquePoints }

    func cross(_ origin: TypingCorrectionPoint, _ a: TypingCorrectionPoint, _ b: TypingCorrectionPoint) -> Double {
      (a.x - origin.x) * (b.y - origin.y) - (a.y - origin.y) * (b.x - origin.x)
    }

    var lower = [TypingCorrectionPoint]()
    for point in uniquePoints {
      while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 {
        lower.removeLast()
      }
      lower.append(point)
    }

    var upper = [TypingCorrectionPoint]()
    for point in uniquePoints.reversed() {
      while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 {
        upper.removeLast()
      }
      upper.append(point)
    }

    lower.removeLast()
    upper.removeLast()
    return lower + upper
  }

  private func jsonString<T: Encodable>(for value: T) -> String {
    guard
      let data = try? encoder.encode(value),
      let text = String(data: data, encoding: .utf8)
    else { return "" }
    return text
  }

  private func csvEscape(_ text: String) -> String {
    let escaped = text.replacingOccurrences(of: "\"", with: "\"\"")
    return "\"\(escaped)\""
  }
}
