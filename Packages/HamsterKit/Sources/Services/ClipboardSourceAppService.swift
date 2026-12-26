import Foundation

/// 剪贴板来源 App 服务
/// 说明：键盘扩展无法直接获知宿主 App，这里读取主 App/现有链路写入到 App Group 的来源信息。
public final class ClipboardSourceAppService {
  public static let shared = ClipboardSourceAppService()

  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private var matchedSourceKey: String?
  private let sourceNameKeys = [
    "clipboard_source_app_name",
    "clipboardSourceAppName",
    "clipboard_source_app",
  ]

  private init() {}

  /// 读取待确认的来源 App 名称
  public func pendingSourceAppName() -> String? {
    if let app = readFromExplicitKeys() { return app }
    if let app = readFromHeuristicKeys() { return app }
    return nil
  }

  /// 清理待确认来源（用户点是/否后调用，避免重复询问同一条）
  public func consumePendingSourceAppName() {
    for key in sourceNameKeys {
      defaults?.removeObject(forKey: key)
    }
    if let matchedSourceKey {
      defaults?.removeObject(forKey: matchedSourceKey)
      self.matchedSourceKey = nil
    }
  }
}

private extension ClipboardSourceAppService {
  func readFromExplicitKeys() -> String? {
    for key in sourceNameKeys {
      if let app = normalizedAppName(defaults?.string(forKey: key)) {
        matchedSourceKey = key
        return app
      }
    }
    return nil
  }

  func readFromHeuristicKeys() -> String? {
    guard let defaults else { return nil }
    let all = defaults.dictionaryRepresentation()

    for (key, value) in all {
      let lowerKey = key.lowercased()
      let maybeClipboard = lowerKey.contains("clipboard") || lowerKey.contains("pasteboard")
      let maybeApp = lowerKey.contains("app") || lowerKey.contains("bundle")
      guard maybeClipboard, maybeApp else { continue }
      guard let raw = value as? String else { continue }
      if let app = normalizedAppName(raw) {
        matchedSourceKey = key
        return app
      }
    }
    return nil
  }

  func normalizedAppName(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    // 过滤明显不是 App 名称的冗余值，避免误识别
    if trimmed.count > 80 { return nil }
    if trimmed.contains("{") || trimmed.contains("}") { return nil }
    return trimmed
  }
}
