import Foundation

/// 全拼 → 小鹤双拼编码转换器
public struct FlypyConverter {
  // MARK: - 声母映射（双字母声母 → 单键）

  private static let initialMap: [(String, String)] = [
    ("zh", "v"), ("ch", "i"), ("sh", "u"),
  ]

  // 单字母声母保持不变
  private static let singleInitials: Set<Character> = [
    "b", "p", "m", "f", "d", "t", "n", "l",
    "g", "k", "h", "j", "q", "x",
    "r", "z", "c", "s", "y", "w",
  ]

  // MARK: - 韵母映射（按长度降序匹配）

  private static let finalMap: [(String, String)] = [
    // 4字母韵母
    ("iang", "l"), ("iong", "s"), ("uang", "l"),
    // 3字母韵母
    ("ang", "h"), ("eng", "g"), ("ong", "s"), ("ing", "k"),
    ("iao", "n"), ("ian", "m"), ("uai", "k"), ("uan", "r"),
    // 2字母韵母
    ("ai", "d"), ("an", "j"), ("ao", "c"), ("ei", "w"), ("en", "f"),
    ("er", "r"), ("ia", "x"), ("ie", "p"), ("in", "b"), ("iu", "q"),
    ("ou", "z"), ("ua", "x"), ("ue", "t"), ("ui", "v"), ("un", "y"),
    ("uo", "o"), ("ve", "t"),
    // 1字母韵母（保持不变）
    ("a", "a"), ("o", "o"), ("e", "e"), ("i", "i"), ("u", "u"), ("v", "v"),
  ]

  // MARK: - 所有合法全拼音节（用于切分）

  private static let validSyllables: Set<String> = {
    // 完整的普通话拼音音节表
    let syllables = [
      // 零声母
      "a", "ai", "an", "ang", "ao",
      "e", "ei", "en", "eng", "er",
      "o", "ou",
      // b
      "ba", "bai", "ban", "bang", "bao", "bei", "ben", "beng", "bi", "bian", "biao", "bie", "bin", "bing", "bo", "bu",
      // p
      "pa", "pai", "pan", "pang", "pao", "pei", "pen", "peng", "pi", "pian", "piao", "pie", "pin", "ping", "po", "pou", "pu",
      // m
      "ma", "mai", "man", "mang", "mao", "mei", "men", "meng", "mi", "mian", "miao", "mie", "min", "ming", "miu", "mo", "mou", "mu",
      // f
      "fa", "fan", "fang", "fei", "fen", "feng", "fo", "fou", "fu",
      // d
      "da", "dai", "dan", "dang", "dao", "de", "dei", "den", "deng", "di", "dian", "diao", "die", "ding", "diu", "dong", "dou", "du", "duan", "dui", "dun", "duo",
      // t
      "ta", "tai", "tan", "tang", "tao", "te", "teng", "ti", "tian", "tiao", "tie", "ting", "tong", "tou", "tu", "tuan", "tui", "tun", "tuo",
      // n
      "na", "nai", "nan", "nang", "nao", "ne", "nei", "nen", "neng", "ni", "nian", "niang", "niao", "nie", "nin", "ning", "niu", "nong", "nou", "nu", "nuan", "nue", "nuo", "nv", "nve",
      // l
      "la", "lai", "lan", "lang", "lao", "le", "lei", "leng", "li", "lia", "lian", "liang", "liao", "lie", "lin", "ling", "liu", "lo", "long", "lou", "lu", "luan", "lue", "lun", "luo", "lv", "lve",
      // g
      "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen", "geng", "gong", "gou", "gu", "gua", "guai", "guan", "guang", "gui", "gun", "guo",
      // k
      "ka", "kai", "kan", "kang", "kao", "ke", "kei", "ken", "keng", "kong", "kou", "ku", "kua", "kuai", "kuan", "kuang", "kui", "kun", "kuo",
      // h
      "ha", "hai", "han", "hang", "hao", "he", "hei", "hen", "heng", "hong", "hou", "hu", "hua", "huai", "huan", "huang", "hui", "hun", "huo",
      // j
      "ji", "jia", "jian", "jiang", "jiao", "jie", "jin", "jing", "jiong", "jiu", "ju", "juan", "jue", "jun",
      // q
      "qi", "qia", "qian", "qiang", "qiao", "qie", "qin", "qing", "qiong", "qiu", "qu", "quan", "que", "qun",
      // x
      "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing", "xiong", "xiu", "xu", "xuan", "xue", "xun",
      // zh
      "zha", "zhai", "zhan", "zhang", "zhao", "zhe", "zhei", "zhen", "zheng", "zhi", "zhong", "zhou", "zhu", "zhua", "zhuai", "zhuan", "zhuang", "zhui", "zhun", "zhuo",
      // ch
      "cha", "chai", "chan", "chang", "chao", "che", "chen", "cheng", "chi", "chong", "chou", "chu", "chua", "chuai", "chuan", "chuang", "chui", "chun", "chuo",
      // sh
      "sha", "shai", "shan", "shang", "shao", "she", "shei", "shen", "sheng", "shi", "shou", "shu", "shua", "shuai", "shuan", "shuang", "shui", "shun", "shuo",
      // r
      "ran", "rang", "rao", "re", "ren", "reng", "ri", "rong", "rou", "ru", "rua", "ruan", "rui", "run", "ruo",
      // z
      "za", "zai", "zan", "zang", "zao", "ze", "zei", "zen", "zeng", "zi", "zong", "zou", "zu", "zuan", "zui", "zun", "zuo",
      // c
      "ca", "cai", "can", "cang", "cao", "ce", "cen", "ceng", "ci", "cong", "cou", "cu", "cuan", "cui", "cun", "cuo",
      // s
      "sa", "sai", "san", "sang", "sao", "se", "sen", "seng", "si", "song", "sou", "su", "suan", "sui", "sun", "suo",
      // y
      "ya", "yan", "yang", "yao", "ye", "yi", "yin", "ying", "yo", "yong", "you", "yu", "yuan", "yue", "yun",
      // w
      "wa", "wai", "wan", "wang", "wei", "wen", "weng", "wo", "wu",
    ]
    return Set(syllables)
  }()

  // MARK: - Public API

  /// 将全拼字符串转换为小鹤双拼编码
  /// 例: "nihao" → "nihc", "shijie" → "uijp"
  public static func convert(_ fullPinyin: String) -> String? {
    let lower = fullPinyin.lowercased().trimmingCharacters(in: .whitespaces)
    guard !lower.isEmpty else { return nil }

    // 如果包含空格，按空格分割音节分别转换
    if lower.contains(" ") {
      let parts = lower.components(separatedBy: " ").filter { !$0.isEmpty }
      let converted = parts.compactMap { convertSyllable($0) }
      guard converted.count == parts.count else { return nil }
      return converted.joined()
    }

    // 无空格，需要自动切分音节
    guard let syllables = splitSyllables(lower) else { return nil }
    let converted = syllables.compactMap { convertSyllable($0) }
    guard converted.count == syllables.count else { return nil }
    return converted.joined()
  }

  // MARK: - 音节转换

  /// 将单个全拼音节转换为双拼（2个字符）
  static func convertSyllable(_ syllable: String) -> String? {
    var initial = ""
    var final = syllable

    // 提取声母
    for (full, mapped) in initialMap {
      if syllable.hasPrefix(full) {
        initial = mapped
        final = String(syllable.dropFirst(full.count))
        break
      }
    }
    if initial.isEmpty, let first = syllable.first, singleInitials.contains(first) {
      initial = String(first)
      final = String(syllable.dropFirst())
    }

    // 零声母音节特殊处理（小鹤双拼规则）
    if initial.isEmpty {
      // 单字母零声母: a→aa, e→ee, o→oo
      if final.count == 1 && "aeo".contains(final) {
        return final + final
      }
      // 多字母零声母: 首字母重复作为声母键 + 韵母键
      // 例: ai→ai, an→an, ang→ah, ao→ao, ei→ei, en→en, eng→eg, er→er, ou→ou
      let firstChar = String(final.prefix(1))
      let remaining = String(final.dropFirst())
      if remaining.isEmpty { return final + final }
      // 查找韵母映射
      for (pattern, key) in finalMap {
        if remaining == pattern {
          return firstChar + key
        }
      }
      // 如果韵母本身就是单字符（如 ai 中的 i），直接拼接
      return firstChar + remaining
    }

    // 有声母的情况
    if final.isEmpty {
      return nil // 无效：只有声母没有韵母
    }

    // 查找韵母映射
    for (pattern, key) in finalMap {
      if final == pattern {
        return initial + key
      }
    }

    return nil // 无法识别的韵母
  }

  // MARK: - 音节切分

  /// 将连续全拼字符串切分为音节数组（动态规划，最大匹配）
  static func splitSyllables(_ pinyin: String) -> [String]? {
    let n = pinyin.count
    guard n > 0 else { return [] }

    let chars = Array(pinyin)
    // dp[i] = 从位置 i 开始的最优切分结果，nil 表示无法切分
    var cache: [Int: [String]?] = [:]

    func solve(_ start: Int) -> [String]? {
      if start == n { return [] }
      if let cached = cache[start] { return cached }

      var best: [String]?
      // 尝试从 start 开始的所有可能音节长度（1~6）
      let maxLen = min(6, n - start)
      for len in (1 ... maxLen).reversed() {
        let candidate = String(chars[start ..< start + len])
        guard validSyllables.contains(candidate) else { continue }
        if let rest = solve(start + len) {
          let result = [candidate] + rest
          // 优先选音节更少（即更长匹配）的方案
          if best == nil || result.count < best!.count {
            best = result
          }
        }
      }
      cache[start] = best
      return best
    }

    return solve(0)
  }
}
