//
//  WordAssociationEngine.swift
//
//  二级联想引擎：根据已上屏文字推荐后续候选词。
//  通过记录用户连续输入的词对来学习联想关系。
//

import Foundation
import HamsterKit

public class WordAssociationEngine {
  public static let shared = WordAssociationEngine()

  /// 联想候选标记 index
  static let associationIndex = -2

  /// 最多返回的联想候选数
  private let maxSuggestions = 16
  /// 期望最少联想候选数（不足时走兜底补齐）
  private let minSuggestions = 10

  /// 最多存储的词条数（避免内存膨胀）
  private let maxEntries = 120000

  /// 每个 key 最多保留的 follower 数
  private let maxFollowersPerKey = 64

  /// 兜底全局热词 key
  private let globalHotKey = "__global__"

  /// 内存中的联想表：[前词: [后词: 频次]]
  private var associations: [String: [String: Int]] = [:]
  /// 用户显式删除的联想词：[查询词: 被屏蔽候选]
  private var suppressedByQuery: [String: Set<String>] = [:]

  /// 是否已加载
  private var loaded = false

  /// 持久化 key
  private let storageKey = "word_association_data"
  private let suppressionStorageKey = "word_association_suppression_data"
  private let corpusSeedVersionKey = "word_association_seed_version"
  private let corpusSeedVersion = 3
  private let debugKey = "word_association_debug_enabled"
  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private let lock = NSLock()
  private var corpusSeedInProgress = false
  private var queryStats = QueryStats()

  private init() {}

  /// 是否输出联想调试日志（默认 false）
  public var isDebugEnabled: Bool {
    get { (defaults?.object(forKey: debugKey) as? Bool) ?? false }
    set { defaults?.set(newValue, forKey: debugKey) }
  }

  @inline(__always)
  private func withLock<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  private struct QueryStats {
    var total = 0
    var empty = 0
    var returnedTotal = 0
    var returnedBuckets: [Int: Int] = [:]
  }

  private func trimFollowers(_ followers: [String: Int], to limit: Int) -> [String: Int] {
    guard followers.count > limit else { return followers }
    var trimmed: [String: Int] = [:]
    for (key, value) in followers.sorted(by: { $0.value > $1.value }).prefix(limit) {
      trimmed[key] = value
    }
    return trimmed
  }

  // MARK: - 查询联想

  /// 获取给定词的联想候选，聚合多种匹配策略，按加权频次降序排列
  func getAssociations(for word: String) -> [String] {
    loadIfNeeded()
    guard !word.isEmpty else { return [] }
    let table = withLock { associations }

    // 聚合得分：[候选词: 加权得分]
    var scores: [String: Double] = [:]
    var strategyHits: [String: Int] = [:]

    func addFollowers(_ followers: [String: Int]?, weight: Double, strategy: String) {
      guard let followers else { return }
      strategyHits[strategy, default: 0] += followers.count
      for (w, freq) in followers {
        scores[w, default: 0] += Double(freq) * weight
      }
    }

    // 策略1：完整词匹配（最高权重）
    addFollowers(table[word], weight: 3.0, strategy: "exact")

    // 策略2：最后2个字匹配
    if word.count >= 2 {
      let suffix2 = String(word.suffix(2))
      addFollowers(table[suffix2], weight: 2.2, strategy: "suffix2")
    }

    // 策略3：最后1个字匹配
    if word.count >= 1 {
      let suffix1 = String(word.suffix(1))
      addFollowers(table[suffix1], weight: 1.6, strategy: "suffix1")
      if word.count >= 2 {
        let prefix2 = String(word.prefix(2))
        addFollowers(table[prefix2], weight: 1.3, strategy: "prefix2")
      }
    }

    // 策略4：词内双字块匹配（降低错配）
    if word.count >= 2 {
      let chars = Array(word)
      for idx in 0..<(chars.count - 1) {
        let key = String(chars[idx...idx + 1])
        addFollowers(table[key], weight: 0.9, strategy: "chunk2")
      }
    }

    // 策略5：逐字匹配聚合（对词中每个字查联想，低权重补齐）
    if word.count >= 2 {
      for char in word {
        let key = String(char)
        addFollowers(table[key], weight: 0.45, strategy: "char")
      }
    }

    // 策略6：候选不足时，补全局热词，避免“只有1-2个词”
    if scores.count < minSuggestions {
      addFollowers(table[globalHotKey], weight: 0.2, strategy: "global")
    }

    // 过滤掉与输入词本身相同的候选
    scores.removeValue(forKey: word)
    // 过滤用户显式删除的候选
    let suppressed = withLock { suppressedByQuery[word] ?? [] }
    for blocked in suppressed {
      scores.removeValue(forKey: blocked)
    }
    // 过滤掉单字重复（如果输入包含该字则降权但不完全移除）
    for char in word {
      let c = String(char)
      if let s = scores[c], s < 3.0 {
        scores.removeValue(forKey: c)
      }
    }

    guard !scores.isEmpty else {
      if isDebugEnabled {
        print("[Assoc] query empty word=\(word)")
      }
      return []
    }

    let result = scores
      .sorted { $0.value > $1.value }
      .prefix(maxSuggestions)
      .map(\.key)

    // 二次兜底：如果仍少于最低候选数，直接从全局热词 topN 补齐
    let filled = fillCandidatesIfNeeded(
      base: result,
      word: word,
      table: table,
      targetCount: minSuggestions
    )

    recordQueryStats(returnedCount: filled.count)
    if isDebugEnabled {
      print("[Assoc] query word=\(word) result=\(filled.count) hits=\(strategyHits)")
    }
    return filled
  }

  /// 屏蔽某个查询词下的候选（用于长按删除联想词）
  func suppressAssociation(for queryWord: String, suggestion: String) {
    loadIfNeeded()
    let query = queryWord.trimmingCharacters(in: .whitespacesAndNewlines)
    let item = suggestion.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty, !item.isEmpty else { return }

    withLock {
      var suppressed = suppressedByQuery[query, default: Set<String>()]
      suppressed.insert(item)
      suppressedByQuery[query] = suppressed
    }
    saveSuppression()
  }

  private func fillCandidatesIfNeeded(
    base: [String],
    word: String,
    table: [String: [String: Int]],
    targetCount: Int
  ) -> [String] {
    if base.count >= targetCount { return base }
    guard let global = table[globalHotKey], !global.isEmpty else { return base }

    var merged = base
    var seen = Set(base)
    seen.insert(word)
    let wordChars = Set(word.map(String.init))

    for candidate in global.sorted(by: { $0.value > $1.value }).map(\.key) {
      if merged.count >= maxSuggestions { break }
      if seen.contains(candidate) { continue }
      if candidate.count == 1, wordChars.contains(candidate) { continue }
      merged.append(candidate)
      seen.insert(candidate)
      if merged.count >= targetCount { break }
    }
    return merged
  }

  private func recordQueryStats(returnedCount: Int) {
    withLock {
      queryStats.total += 1
      queryStats.returnedTotal += returnedCount
      queryStats.returnedBuckets[returnedCount, default: 0] += 1
      if returnedCount == 0 {
        queryStats.empty += 1
      }

      guard isDebugEnabled, queryStats.total % 50 == 0 else { return }
      let total = max(1, queryStats.total)
      let avg = Double(queryStats.returnedTotal) / Double(total)
      let emptyRate = Double(queryStats.empty) / Double(total)
      let p90 = estimateP90(from: queryStats.returnedBuckets, total: total)
      print("[Assoc] stats total=\(total) avg=\(String(format: "%.2f", avg)) emptyRate=\(String(format: "%.3f", emptyRate)) p90=\(p90)")
    }
  }

  private func estimateP90(from buckets: [Int: Int], total: Int) -> Int {
    let threshold = Int(ceil(Double(total) * 0.9))
    var cumulative = 0
    for value in buckets.keys.sorted() {
      cumulative += buckets[value, default: 0]
      if cumulative >= threshold {
        return value
      }
    }
    return 0
  }

  // MARK: - 学习

  /// 记录一次联想关系（前词 → 后词）
  func recordAssociation(from previousWord: String, to currentWord: String) {
    loadIfNeeded()
    guard !previousWord.isEmpty, !currentWord.isEmpty else { return }
    guard previousWord != currentWord else { return }

    // 记录完整词
    record(key: previousWord, value: currentWord)

    // 也记录最后1-2个字作为 key，增加匹配率
    if previousWord.count > 1 {
      let last2 = String(previousWord.suffix(min(2, previousWord.count)))
      if last2 != previousWord {
        record(key: last2, value: currentWord)
      }
    }
    if previousWord.count > 1 {
      let last1 = String(previousWord.suffix(1))
      record(key: last1, value: currentWord)
    }

    // 记录每个字 → 后词（帮助逐字匹配策略积累数据）
    for char in previousWord {
      let key = String(char)
      if key != previousWord {
        record(key: key, value: currentWord)
      }
    }
    // 记录全局热词（仅用于补齐候选）
    record(key: globalHotKey, value: currentWord)

    scheduleSave()
  }

  private func record(key: String, value: String) {
    withLock {
      var followers = associations[key, default: [:]]
      followers[value, default: 0] += 1
      if followers.count > maxFollowersPerKey * 2 {
        followers = trimFollowers(followers, to: maxFollowersPerKey)
      }
      associations[key] = followers
    }
  }

  // MARK: - 持久化

  private var saveScheduled = false

  private func loadIfNeeded() {
    let shouldLoad = withLock {
      if loaded { return false }
      loaded = true
      return true
    }
    guard shouldLoad else { return }

    load()
    loadSuppression()
    if withLock({ associations.isEmpty }) {
      seedFallbackAssociations()
      scheduleSave()
    }

    scheduleCorpusSeedingIfNeeded()
  }

  private func load() {
    guard let data = defaults?.data(forKey: storageKey),
          let decoded = try? JSONDecoder().decode([String: [String: Int]].self, from: data)
    else { return }
    withLock {
      associations = decoded
    }
    if isDebugEnabled {
      let keyCount = decoded.count
      let pairCount = decoded.values.reduce(0) { $0 + $1.count }
      print("[Assoc] load keys=\(keyCount) pairs=\(pairCount)")
    }
  }

  private func loadSuppression() {
    guard let data = defaults?.data(forKey: suppressionStorageKey),
          let decoded = try? JSONDecoder().decode([String: [String]].self, from: data)
    else { return }
    withLock {
      suppressedByQuery = decoded.reduce(into: [:]) { partialResult, pair in
        partialResult[pair.key] = Set(pair.value)
      }
    }
  }

  private func scheduleSave() {
    let shouldSchedule = withLock {
      if saveScheduled { return false }
      saveScheduled = true
      return true
    }
    guard shouldSchedule else { return }

    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) { [weak self] in
      guard let self else { return }
      self.save()
      self.withLock {
        self.saveScheduled = false
      }
    }
  }

  private func save() {
    trimIfNeeded()
    let snapshot = withLock { associations }
    guard let data = try? JSONEncoder().encode(snapshot) else { return }
    defaults?.set(data, forKey: storageKey)
  }

  private func saveSuppression() {
    let snapshot: [String: [String]] = withLock {
      suppressedByQuery.reduce(into: [:]) { partialResult, pair in
        partialResult[pair.key] = Array(pair.value)
      }
    }
    guard let data = try? JSONEncoder().encode(snapshot) else { return }
    defaults?.set(data, forKey: suppressionStorageKey)
  }

  /// 如果条目过多，裁剪低频条目
  private func trimIfNeeded() {
    withLock {
      var totalEntries = associations.values.reduce(0) { $0 + $1.count }
      guard totalEntries > maxEntries else { return }

      // 先清理低频词对
      for key in associations.keys {
        associations[key] = associations[key]?.filter { $0.value > 1 }
        if associations[key]?.isEmpty == true {
          associations.removeValue(forKey: key)
        }
      }

      totalEntries = associations.values.reduce(0) { $0 + $1.count }
      guard totalEntries > maxEntries else { return }

      // 再限制每个 key 的 follower 数
      for key in associations.keys {
        guard var followers = associations[key], followers.count > maxFollowersPerKey else { continue }
        followers = trimFollowers(followers, to: maxFollowersPerKey)
        associations[key] = followers
      }
    }
  }

  // MARK: - 语料初始化

  private func scheduleCorpusSeedingIfNeeded() {
    guard (defaults?.integer(forKey: corpusSeedVersionKey) ?? 0) < corpusSeedVersion else { return }

    let shouldRun = withLock {
      if corpusSeedInProgress { return false }
      corpusSeedInProgress = true
      return true
    }
    guard shouldRun else { return }

    DispatchQueue.global(qos: .utility).async { [weak self] in
      guard let self else { return }
      let (corpusAssociations, stats) = self.buildAssociationsFromExistingDictionaries()

      if !corpusAssociations.isEmpty {
        self.mergeCorpusAssociations(corpusAssociations)
        self.save()
        self.defaults?.set(self.corpusSeedVersion, forKey: self.corpusSeedVersionKey)
      }
      if self.isDebugEnabled {
        print("[Assoc] seed files=\(stats.fileCount) lines=\(stats.lineCount) ingested=\(stats.ingestedCount) keys=\(corpusAssociations.count)")
      }

      self.withLock {
        self.corpusSeedInProgress = false
      }
    }
  }

  private func mergeCorpusAssociations(_ extra: [String: [String: Int]]) {
    withLock {
      for (key, followers) in extra {
        var merged = associations[key, default: [:]]
        for (follower, freq) in followers {
          merged[follower, default: 0] += freq
        }
        if merged.count > maxFollowersPerKey * 2 {
          merged = trimFollowers(merged, to: maxFollowersPerKey)
        }
        associations[key] = merged
      }
    }
  }

  private struct SeedStats {
    var fileCount = 0
    var lineCount = 0
    var ingestedCount = 0
  }

  private func buildAssociationsFromExistingDictionaries() -> ([String: [String: Int]], SeedStats) {
    var result: [String: [String: Int]] = [:]
    var stats = SeedStats()
    let sharedSupport = FileManager.sandboxSharedSupportDirectory
    let userData = FileManager.sandboxUserDataDirectory

    parseEssay(at: sharedSupport.appendingPathComponent("essay.txt"), into: &result, stats: &stats)
    parseCustomPhrase(at: sharedSupport.appendingPathComponent("custom_phrase.txt"), into: &result, stats: &stats)
    parseCustomPhrase(at: userData.appendingPathComponent("custom_phrase.txt"), into: &result, stats: &stats)

    // 扫描用户词典目录下所有 dict 文件，避免只吃到固定三个词库
    for dictURL in collectRimeDictFiles(root: userData).prefix(50) {
      parseRimeDict(at: dictURL, into: &result, stats: &stats)
    }
    for dictURL in collectRimeDictFiles(root: sharedSupport).prefix(20) {
      parseRimeDict(at: dictURL, into: &result, stats: &stats)
    }

    for key in result.keys {
      guard var followers = result[key] else { continue }
      if followers.count > maxFollowersPerKey {
        followers = trimFollowers(followers, to: maxFollowersPerKey)
        result[key] = followers
      }
    }

    return (result, stats)
  }

  private func collectRimeDictFiles(root: URL) -> [URL] {
    guard let enumerator = FileManager.default.enumerator(
      at: root,
      includingPropertiesForKeys: [.isRegularFileKey],
      options: [.skipsHiddenFiles, .skipsPackageDescendants]
    ) else { return [] }

    var files: [URL] = []
    for case let fileURL as URL in enumerator {
      guard fileURL.pathExtension == "yaml" else { continue }
      if fileURL.lastPathComponent.hasSuffix(".dict.yaml") {
        files.append(fileURL)
      }
    }
    return files.sorted { $0.path < $1.path }
  }

  private func parseEssay(at fileURL: URL, into table: inout [String: [String: Int]], stats: inout SeedStats) {
    guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
    stats.fileCount += 1
    var lineCount = 0

    for rawLine in content.split(whereSeparator: \.isNewline) {
      let line = String(rawLine)
      lineCount += 1
      if lineCount > 120_000 {
        break
      }

      let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard parts.count >= 2 else { continue }
      let phrase = String(parts[0])
      let freq = Int(parts[1]) ?? 0
      guard freq >= 10 else { continue }

      self.ingest(phrase: phrase, weight: freq, into: &table, stats: &stats)
    }
    stats.lineCount += lineCount
  }

  private func parseCustomPhrase(at fileURL: URL, into table: inout [String: [String: Int]], stats: inout SeedStats) {
    guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
    stats.fileCount += 1

    var lineCount = 0
    for rawLine in content.split(whereSeparator: \.isNewline) {
      let line = String(rawLine)
      lineCount += 1
      guard !line.isEmpty, !line.hasPrefix("#") else { continue }
      let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard let phrase = parts.first else { continue }
      let weight = parts.count >= 3 ? (Int(parts[2]) ?? 1) : 1
      self.ingest(phrase: String(phrase), weight: weight, into: &table, stats: &stats)
    }
    stats.lineCount += lineCount
  }

  private func parseRimeDict(at fileURL: URL, into table: inout [String: [String: Int]], stats: inout SeedStats) {
    guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
    stats.fileCount += 1
    var inHeader = false
    var lineCount = 0

    for rawLine in content.split(whereSeparator: \.isNewline) {
      let line = String(rawLine)
      if line == "---" {
        inHeader = true
        continue
      }
      if line == "..." {
        inHeader = false
        continue
      }
      if inHeader || line.isEmpty || line.hasPrefix("#") { continue }

      lineCount += 1
      if lineCount > 180_000 {
        break
      }

      let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard parts.count >= 2 else { continue }
      let phrase = String(parts[0])
      let weight = parts.count >= 3 ? (Int(parts[2]) ?? 1) : 1
      guard weight >= 5 else { continue }
      self.ingest(phrase: phrase, weight: weight, into: &table, stats: &stats)
    }
    stats.lineCount += lineCount
  }

  private func ingest(phrase: String, weight: Int, into table: inout [String: [String: Int]], stats: inout SeedStats) {
    let term = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
    guard term.count >= 2, term.count <= 8 else { return }
    guard isCandidateToken(term) else { return }

    let delta = normalizedSeedWeight(weight)
    let chars = Array(term)

    for split in 1..<chars.count {
      let leftLength = split
      let rightLength = chars.count - split
      guard leftLength <= 4, rightLength <= 4 else { continue }

      let key = String(chars[..<split])
      let follower = String(chars[split...])
      guard key != follower, isCandidateToken(key), isCandidateToken(follower) else { continue }

      var followers = table[key, default: [:]]
      followers[follower, default: 0] += delta
      table[key] = followers
      // 维护全局热词，用于候选补齐
      var globalFollowers = table[globalHotKey, default: [:]]
      globalFollowers[follower, default: 0] += max(1, delta / 2)
      table[globalHotKey] = globalFollowers
      stats.ingestedCount += 1
    }
  }

  private func normalizedSeedWeight(_ raw: Int) -> Int {
    let safe = max(1, raw)
    let value = Int(log(Double(safe)) + 1.0)
    return min(8, max(1, value))
  }

  private func isCandidateToken(_ text: String) -> Bool {
    guard !text.isEmpty, text.count <= 8 else { return false }
    return text.unicodeScalars.allSatisfy { scalar in
      isCJK(scalar) || scalar == "·"
    }
  }

  private func isCJK(_ scalar: UnicodeScalar) -> Bool {
    switch scalar.value {
    case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF:
      return true
    default:
      return false
    }
  }

  // MARK: - 兜底 seed

  private func seedFallbackAssociations() {
    let seeds: [(String, [String])] = [
      ("我", ["们", "的", "是", "在", "觉得", "可以"]),
      ("你", ["好", "们", "的", "是", "可以", "在"]),
      ("他", ["的", "是", "在", "们"]),
      ("今天", ["下午", "晚上", "早上", "有空"]),
      ("明天", ["见", "上午", "下午", "再说"]),
      ("现在", ["可以", "开始", "怎么办"]),
      ("谢谢", ["你", "大家", "了"]),
      ("不好意思", ["打扰", "啊", "了"]),
      ("工作", ["安排", "进度", "完成", "计划"]),
      ("会议", ["安排", "开始", "结束", "纪要"]),
      ("项目", ["进度", "安排", "计划", "需求"]),
      ("问题", ["解决", "分析", "定位", "反馈"]),
      ("可以", ["吗", "的", "先", "试试"]),
      ("需要", ["你", "我", "时间", "帮助"]),
      ("好的", ["收到", "我知道", "谢谢"]),
      ("没问题", ["的", "我来", "放心"])
    ]

    for (word, followers) in seeds {
      for (idx, follower) in followers.enumerated() {
        let score = max(1, followers.count - idx)
        withLock {
          var dict = associations[word, default: [:]]
          dict[follower, default: 0] += score
          associations[word] = dict
        }
      }
    }
  }
}
