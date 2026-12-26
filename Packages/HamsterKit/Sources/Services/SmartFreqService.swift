import Foundation
import OSLog

/// 智能调频服务 - 静默分析 GURU 记录，自动优化候选词排序并添加新词
public class SmartFreqService {
  public static let shared = SmartFreqService()

  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private let configKey = "smart_freq_config"
  private let resultsKey = "smart_freq_results"
  private let logger = Logger(subsystem: "com.hamster", category: "SmartFreq")

  private let maxResults = 50

  // MARK: - Prompt

  public static let defaultPrompt = """
你是中文输入法词频优化专家。根据用户输入记录，分析高频词汇和用语习惯，输出词频调整规则。

## 输出格式（严格遵守，每行一条，用 Tab 分隔）

频率调整（只需要词语，不需要编码）：
FREQ\tboost\t词语
FREQ\tdemote\t词语

新词添加（用户反复输入但标准词库可能没有的词/短语，需要全拼编码）：
NEW\t全拼编码\t词语

## 规则

1. boost = 该词在用户输入中高频出现，应提升到候选前列
2. demote = 该词干扰了用户常用词的输入，应降低优先级
3. 新词的全拼编码 = 声母韵母连写无空格（如"你好"→"nihao"，"世界"→"shijie"）
4. 只输出有明确依据的调整，不猜测
5. 新词仅限用户多次输入的非标准词汇/缩写/网络用语/人名/专有名词
6. 单次最多 50 条规则
7. 不要输出任何其他文本，只输出规则行

## 用户输入记录

{data}
"""

  // MARK: - Config

  public var config: SmartFreqConfig {
    get {
      guard let data = defaults?.data(forKey: configKey),
            let c = try? JSONDecoder().decode(SmartFreqConfig.self, from: data)
      else { return SmartFreqConfig() }
      return c
    }
    set {
      defaults?.set(try? JSONEncoder().encode(newValue), forKey: configKey)
    }
  }

  // MARK: - Results

  public var results: [SmartFreqResult] {
    get {
      guard let data = defaults?.data(forKey: resultsKey),
            let r = try? JSONDecoder().decode([SmartFreqResult].self, from: data)
      else { return [] }
      return r.sorted { $0.date > $1.date }
    }
    set {
      let trimmed = newValue.sorted { $0.date > $1.date }.prefix(maxResults)
      defaults?.set(try? JSONEncoder().encode(Array(trimmed)), forKey: resultsKey)
    }
  }

  // MARK: - Aggregate Stats

  /// 累计调频次数（boost + demote）
  public var totalFreqAdjustments: Int {
    results.reduce(0) { $0 + $1.boostCount + $1.demoteCount }
  }

  /// 累计新增词数
  public var totalNewPhrases: Int {
    results.reduce(0) { $0 + $1.newPhraseCount }
  }

  /// 当月 Token 消耗
  public var currentMonthTokens: Int {
    let cfg = config
    let currentMonth = Self.monthString(for: Date())
    return cfg.budgetMonth == currentMonth ? cfg.monthlyTokensUsed : 0
  }

  public func deleteResult(_ id: UUID) {
    results = results.filter { $0.id != id }
  }

  /// 清空所有规则文件
  public func resetAllRules() {
    let rulesURL = Self.rulesFileURL
    let phrasesURL = Self.phrasesFileURL
    try? "".write(to: rulesURL, atomically: true, encoding: .utf8)
    try? "".write(to: phrasesURL, atomically: true, encoding: .utf8)
    results = []
    var cfg = config
    cfg.monthlyTokensUsed = 0
    config = cfg
    logger.info("SmartFreq: all rules reset")
  }

  // MARK: - File Paths

  /// 调频规则文件路径（App Group 内 RIME userData 目录）
  public static var rulesFileURL: URL {
    FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("smart_freq_rules.txt")
  }

  /// 新词规则文件路径
  public static var phrasesFileURL: URL {
    FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("smart_freq_phrases.txt")
  }

  // MARK: - Trigger Check

  public var shouldRun: Bool {
    let cfg = config
    guard cfg.isEnabled else { return false }
    let provider = AIService.shared.selectedProvider
    guard !AIService.shared.apiKey(for: provider).isEmpty else { return false }
    // Token 预算检查
    if cfg.monthlyTokenBudget > 0 {
      let currentMonth = Self.monthString(for: Date())
      if cfg.budgetMonth == currentMonth && cfg.monthlyTokensUsed >= cfg.monthlyTokenBudget {
        return false
      }
    }
    guard let lastRun = cfg.lastRunDate else { return true }
    let minInterval = TimeInterval(cfg.intervalMinutes * 60)
    return Date().timeIntervalSince(lastRun) >= minInterval
  }

  public func runIfNeeded() async {
    let log = LogService.shared
    let cfg = config
    guard cfg.isEnabled else {
      log.log("跳过：未启用智能调频", tag: "SmartFreq")
      return
    }
    let provider = AIService.shared.selectedProvider
    guard !AIService.shared.apiKey(for: provider).isEmpty else {
      log.log("跳过：\(provider.rawValue) API Key 未配置", level: .warn, tag: "SmartFreq")
      return
    }
    if cfg.monthlyTokenBudget > 0 {
      let currentMonth = Self.monthString(for: Date())
      if cfg.budgetMonth == currentMonth && cfg.monthlyTokensUsed >= cfg.monthlyTokenBudget {
        log.log("跳过：月度 Token 预算已用完（\(cfg.monthlyTokensUsed)/\(cfg.monthlyTokenBudget)）", level: .warn, tag: "SmartFreq")
        return
      }
    }
    if let lastRun = cfg.lastRunDate {
      let elapsed = Date().timeIntervalSince(lastRun)
      let minInterval = TimeInterval(cfg.intervalMinutes * 60)
      guard elapsed >= minInterval else {
        let remaining = Int((minInterval - elapsed) / 60)
        log.log("跳过：距上次运行仅 \(Int(elapsed / 60)) 分钟，还需等待 \(remaining) 分钟", tag: "SmartFreq")
        return
      }
    }

    // 立即更新 lastRunDate，防止并发重入
    var updatedCfg = cfg
    updatedCfg.lastRunDate = Date()
    config = updatedCfg
    log.log("开始执行智能调频分析（间隔 \(cfg.intervalMinutes) 分钟）", tag: "SmartFreq")

    await run()
  }

  // MARK: - Core Analysis

  private func run() async {
    let log = LogService.shared
    let cfg = config

    // 一次性清理旧格式规则（全拼编码的 3 字段 rules 和全拼 phrases）
    let migrationKey = "smart_freq_v2_migrated"
    if defaults?.bool(forKey: migrationKey) != true {
      log.log("清理旧格式规则文件（全拼→双拼迁移）", tag: "SmartFreq")
      try? "".write(to: Self.rulesFileURL, atomically: true, encoding: .utf8)
      try? "".write(to: Self.phrasesFileURL, atomically: true, encoding: .utf8)
      defaults?.set(true, forKey: migrationKey)
    }

    let guruText = loadGURUText(sinceMinutes: cfg.intervalMinutes)
    guard !guruText.isEmpty else {
      log.log("无 GURU 数据（过去 \(cfg.intervalMinutes) 分钟），跳过", level: .warn, tag: "SmartFreq")
      return
    }

    let entryCount = guruText.components(separatedBy: "\n").filter { !$0.isEmpty }.count
    log.log("加载 GURU 记录 \(entryCount) 条，发起 AI 分析请求", tag: "SmartFreq")

    let prompt = Self.defaultPrompt
      .replacingOccurrences(of: "{data}", with: guruText)

    let result = await callAIWithUsage(prompt: prompt)

    guard case .success(let (response, usage)) = result else {
      if case .failure(let error) = result {
        log.log("AI 调用失败：\(error.localizedDescription)", level: .error, tag: "SmartFreq")
        // 保存失败结果
        let failResult = SmartFreqResult(
          entriesCount: entryCount, boostCount: 0, demoteCount: 0,
          newPhraseCount: 0, tokensUsed: 0,
          details: ["AI 调用失败：\(error.localizedDescription)"], writeSuccess: false
        )
        var allResults = results
        allResults.insert(failResult, at: 0)
        results = allResults
      }
      return
    }

    let tokensUsed = usage?.totalTokens ?? 0
    log.log("AI 返回成功，消耗 Token: \(tokensUsed)", tag: "SmartFreq")

    let (freqRules, newPhrases) = parseRules(response)

    // 构建详情日志
    var details: [String] = []
    if freqRules.isEmpty && newPhrases.isEmpty {
      let msg = "AI 未返回有效规则（解析结果为空）"
      log.log(msg, level: .warn, tag: "SmartFreq")
      details.append(msg)
    }
    for rule in freqRules {
      let line = "[\(rule.action)] \(rule.word)"
      details.append(line)
    }
    for phrase in newPhrases {
      let line = "[新词] \(phrase.fullPinyin) → \(phrase.code)(双拼) → \(phrase.word)"
      details.append(line)
    }

    // 合并写入文件
    let rulesOK = mergeFreqRules(freqRules)
    let phrasesOK = mergeNewPhrases(newPhrases)
    let writeSuccess = rulesOK && phrasesOK

    if writeSuccess {
      log.log("规则文件写入成功（rules: \(Self.rulesFileURL.path), phrases: \(Self.phrasesFileURL.path)）", tag: "SmartFreq")
    } else {
      log.log("规则文件写入失败！rules=\(rulesOK) phrases=\(phrasesOK)", level: .error, tag: "SmartFreq")
      details.append("文件写入失败：rules=\(rulesOK), phrases=\(phrasesOK)")
    }

    // 验证文件内容
    let rulesContent = try? String(contentsOf: Self.rulesFileURL, encoding: .utf8)
    let phrasesContent = try? String(contentsOf: Self.phrasesFileURL, encoding: .utf8)
    let rulesLineCount = rulesContent?.components(separatedBy: "\n").filter { !$0.isEmpty }.count ?? 0
    let phrasesLineCount = phrasesContent?.components(separatedBy: "\n").filter { !$0.isEmpty }.count ?? 0
    log.log("规则文件验证：rules.txt \(rulesLineCount) 行，phrases.txt \(phrasesLineCount) 行", tag: "SmartFreq")
    details.append("文件状态：rules.txt \(rulesLineCount) 行，phrases.txt \(phrasesLineCount) 行")

    let boostCount = freqRules.filter { $0.action == "boost" }.count
    let demoteCount = freqRules.filter { $0.action == "demote" }.count

    // 保存分析结果
    let analysisResult = SmartFreqResult(
      entriesCount: entryCount,
      boostCount: boostCount,
      demoteCount: demoteCount,
      newPhraseCount: newPhrases.count,
      tokensUsed: tokensUsed,
      details: details,
      writeSuccess: writeSuccess
    )
    var allResults = results
    allResults.insert(analysisResult, at: 0)
    results = allResults

    // 更新 Token 用量
    updateTokenUsage(tokensUsed)

    log.log("完成：boost=\(boostCount) demote=\(demoteCount) new=\(newPhrases.count) tokens=\(tokensUsed) 写入=\(writeSuccess ? "✓" : "✗")", tag: "SmartFreq")
  }

  // MARK: - Data Loading

  private func loadGURUText(sinceMinutes minutes: Int) -> String {
    // 数据窗口至少 24 小时，避免短间隔下样本不足
    let effectiveMinutes = max(minutes, 24 * 60)
    let since = Date().addingTimeInterval(TimeInterval(-effectiveMinutes * 60))
    let calendar = Calendar.current
    var lines: [String] = []

    var cursor = since
    while cursor <= Date() {
      let entries = GURUDataService.shared.entries(for: cursor)
        .filter { $0.startTime >= since && $0.isMeaningful }
      for e in entries {
        let text = String(e.text.prefix(300))
        lines.append(text)
      }
      guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
      cursor = next
    }

    return lines.joined(separator: "\n")
  }

  // MARK: - AI Call

  private func callAIWithUsage(prompt: String) async -> Result<(String, AIUsage?), Error> {
    await withCheckedContinuation { continuation in
      let messages = [AIMessage(role: "user", content: prompt)]
      AIService.shared.chatWithUsage(messages: messages) { result in
        continuation.resume(returning: result)
      }
    }
  }

  // MARK: - Parse Rules

  struct FreqRule {
    let action: String  // "boost" or "demote"
    let word: String
  }

  struct NewPhrase {
    let code: String    // 小鹤双拼编码（由全拼转换而来）
    let word: String
    let fullPinyin: String  // 原始全拼（用于日志）
  }

  func parseRules(_ response: String) -> ([FreqRule], [NewPhrase]) {
    let log = LogService.shared
    var freqRules: [FreqRule] = []
    var newPhrases: [NewPhrase] = []

    for line in response.components(separatedBy: "\n") {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

      let parts = trimmed.components(separatedBy: "\t")

      if parts[0] == "FREQ" && parts.count >= 3 {
        let action = parts[1].lowercased()
        guard action == "boost" || action == "demote" else { continue }
        // 新格式: FREQ\taction\t词语 (3字段)
        // 旧格式: FREQ\taction\tcode\t词语 (4字段) — 取最后一个字段作为词语
        let word = parts[parts.count - 1].trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { continue }
        freqRules.append(FreqRule(action: action, word: word))
      } else if parts.count >= 3 && parts[0] == "NEW" {
        let fullPinyin = parts[1].lowercased().trimmingCharacters(in: .whitespaces)
        let word = parts[2].trimmingCharacters(in: .whitespaces)
        guard !fullPinyin.isEmpty && !word.isEmpty else { continue }
        // 全拼 → 小鹤双拼编码转换
        if let flypyCode = FlypyConverter.convert(fullPinyin) {
          newPhrases.append(NewPhrase(code: flypyCode, word: word, fullPinyin: fullPinyin))
        } else {
          log.log("全拼转双拼失败，跳过该词条", level: .warn, tag: "SmartFreq")
        }
      }
    }

    return (freqRules, newPhrases)
  }

  // MARK: - Write Rules

  @discardableResult
  func mergeFreqRules(_ rules: [FreqRule]) -> Bool {
    guard !rules.isEmpty else { return true }
    let log = LogService.shared
    let url = Self.rulesFileURL

    // 读取现有规则，合并去重
    var existing = loadExistingLines(from: url)
    var existingSet = Set(existing)
    var newCount = 0

    for rule in rules {
      let line = "\(rule.action)\t\(rule.word)"
      if !existingSet.contains(line) {
        existing.append(line)
        existingSet.insert(line)
        newCount += 1
      }
    }

    log.log("合并调频规则：\(rules.count) 条输入，\(newCount) 条新增，总计 \(existing.count) 条", tag: "SmartFreq")

    let content = existing.joined(separator: "\n") + "\n"
    do {
      try content.write(to: url, atomically: true, encoding: .utf8)
      return true
    } catch {
      log.log("写入 rules 文件失败：\(error.localizedDescription)，路径：\(url.path)", level: .error, tag: "SmartFreq")
      return false
    }
  }

  @discardableResult
  func mergeNewPhrases(_ phrases: [NewPhrase]) -> Bool {
    guard !phrases.isEmpty else { return true }
    let log = LogService.shared
    let url = Self.phrasesFileURL

    var existing = loadExistingLines(from: url)
    var existingSet = Set(existing)
    var newCount = 0

    for phrase in phrases {
      let line = "\(phrase.code)\t\(phrase.word)"
      if !existingSet.contains(line) {
        existing.append(line)
        existingSet.insert(line)
        newCount += 1
      }
    }

    log.log("合并新词规则：\(phrases.count) 条输入，\(newCount) 条新增，总计 \(existing.count) 条", tag: "SmartFreq")

    let content = existing.joined(separator: "\n") + "\n"
    do {
      try content.write(to: url, atomically: true, encoding: .utf8)
      return true
    } catch {
      log.log("写入 phrases 文件失败：\(error.localizedDescription)，路径：\(url.path)", level: .error, tag: "SmartFreq")
      return false
    }
  }

  func loadExistingLines(from url: URL) -> [String] {
    guard let content = try? String(contentsOf: url, encoding: .utf8) else { return [] }
    return content.components(separatedBy: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty && !$0.hasPrefix("#") }
  }

  // MARK: - Token Tracking

  private func updateTokenUsage(_ tokens: Int) {
    var cfg = config
    let currentMonth = Self.monthString(for: Date())
    if cfg.budgetMonth != currentMonth {
      cfg.budgetMonth = currentMonth
      cfg.monthlyTokensUsed = tokens
    } else {
      cfg.monthlyTokensUsed += tokens
    }
    config = cfg
  }

  static func monthString(for date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM"
    return formatter.string(from: date)
  }
}
