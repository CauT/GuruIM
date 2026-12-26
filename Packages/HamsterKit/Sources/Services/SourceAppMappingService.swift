import Foundation

public struct SourceAppMapping: Codable, Equatable {
  public let short: String
  public let full: String

  public init(short: String, full: String) {
    self.short = short
    self.full = full
  }
}

public final class SourceAppMappingService {
  public static let shared = SourceAppMappingService()

  private let defaults = UserDefaults(suiteName: HamsterConstants.appGroupName)
  private let encoder = JSONEncoder()
  private let decoder = JSONDecoder()

  private init() {}

  public func mappings() -> [SourceAppMapping] {
    if let data = defaults?.data(forKey: HamsterConstants.guruSourceAppMappingsKey),
       let saved = try? decoder.decode([SourceAppMapping].self, from: data),
       !saved.isEmpty {
      return saved
    }
    return Self.defaultMappings
  }

  public func saveMappings(_ mappings: [SourceAppMapping]) {
    let sanitized = mappings.compactMap { item -> SourceAppMapping? in
      let short = item.short.trimmingCharacters(in: .whitespacesAndNewlines)
      let full = item.full.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !short.isEmpty, !full.isEmpty else { return nil }
      return SourceAppMapping(short: short, full: full)
    }
    guard let data = try? encoder.encode(sanitized) else { return }
    defaults?.set(data, forKey: HamsterConstants.guruSourceAppMappingsKey)
  }

  public func addMapping(short: String, full: String) {
    var current = mappings()
    current.append(SourceAppMapping(short: short, full: full))
    saveMappings(current)
  }

  public func removeMapping(at index: Int) {
    var current = mappings()
    guard current.indices.contains(index) else { return }
    current.remove(at: index)
    saveMappings(current)
  }

  public static let defaultMappings: [SourceAppMapping] = [
    .init(short: "其他", full: "其他"),
    .init(short: "微", full: "微信"),
    .init(short: "飞", full: "飞书"),
    .init(short: "hi", full: "工作软件"),
    .init(short: "豆", full: "豆包"),
    .init(short: "gpt", full: "ChatGPT"),
    .init(short: "Ge", full: "Gemini"),
    .init(short: "ib", full: "IBKR"),
  ]
}
