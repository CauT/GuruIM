//
//  MathExpressionEvaluator.swift
//
//  Created for Hamster keyboard calculator feature.
//

import Foundation

/// Evaluates simple math expressions (+-*/) from keyboard input.
/// Uses a recursive descent parser for safety (no NSExpression).
struct MathExpressionEvaluator {
  /// Attempts to evaluate the input string as a math expression.
  /// Returns the formatted result string, or nil if the input is not a valid expression.
  static func evaluate(_ input: String) -> String? {
    let normalized = normalize(input)
    guard isLikelyExpression(normalized) else { return nil }

    var parser = Parser(normalized)
    guard let result = parser.parseExpression(), parser.isAtEnd else { return nil }
    guard result.isFinite else { return nil }

    return formatResult(result)
  }

  /// 从文本末尾提取数学表达式并计算。
  /// 返回 (计算结果, 表达式在原文中的字符长度)，无合法表达式时返回 nil。
  static func evaluateTrailing(_ text: String) -> (String, Int)? {
    guard !text.isEmpty else { return nil }
    // 从末尾向前扫描，找到可能构成表达式的最长子串
    // 合法字符：数字、运算符、括号、小数点、空格、x/X（乘号）、全角运算符
    let validSet = CharacterSet(charactersIn: "0123456789.+-*/xX×÷()（）＋－＊／ ")
    let chars = Array(text)
    var start = chars.count
    while start > 0 {
      let c = chars[start - 1]
      guard c.unicodeScalars.allSatisfy({ validSet.contains($0) }) else { break }
      start -= 1
    }
    guard start < chars.count else { return nil }
    let trailing = String(chars[start...])
    let exprLength = chars.count - start

    // 标准化并求值
    let normalized = normalize(trailing)
    guard isLikelyExpression(normalized) else { return nil }

    var parser = Parser(normalized)
    guard let result = parser.parseExpression(), parser.isAtEnd else { return nil }
    guard result.isFinite else { return nil }

    return (formatResult(result), exprLength)
  }

  private static func normalize(_ input: String) -> String {
    var s = input
    s = s.replacingOccurrences(of: "\u{FF0B}", with: "+") // ＋
    s = s.replacingOccurrences(of: "\u{FF0D}", with: "-") // －
    s = s.replacingOccurrences(of: "\u{FF0A}", with: "*") // ＊
    s = s.replacingOccurrences(of: "\u{FF0F}", with: "/") // ／
    s = s.replacingOccurrences(of: "\u{00D7}", with: "*") // ×
    s = s.replacingOccurrences(of: "\u{00F7}", with: "/") // ÷
    s = s.replacingOccurrences(of: "\u{FF08}", with: "(") // （
    s = s.replacingOccurrences(of: "\u{FF09}", with: ")") // ）
    s = s.replacingOccurrences(
      of: "(?<=[0-9])\\s*[xX]\\s*(?=[0-9])",
      with: "*",
      options: .regularExpression
    )
    s = s.replacingOccurrences(of: " ", with: "")
    return s
  }

  /// Quick check: must contain digits and at least one operator between digits.
  private static func isLikelyExpression(_ s: String) -> Bool {
    guard !s.isEmpty else { return false }
    let validChars = CharacterSet(charactersIn: "0123456789.+-*/()")
    guard s.unicodeScalars.allSatisfy({ validChars.contains($0) }) else { return false }
    return s.range(of: "[0-9)][+\\-*/][0-9(]", options: .regularExpression) != nil
  }

  private static func formatResult(_ value: Double) -> String {
    if value == value.rounded() && abs(value) < 1e15 {
      return String(format: "%.0f", value)
    }
    let formatted = String(format: "%.10f", value)
    if formatted.contains(".") {
      var trimmed = formatted
      while trimmed.hasSuffix("0") { trimmed.removeLast() }
      if trimmed.hasSuffix(".") { trimmed.removeLast() }
      return trimmed
    }
    return formatted
  }
}

// MARK: - Recursive Descent Parser

/// Grammar:
///   expression = term (('+' | '-') term)*
///   term       = factor (('*' | '/') factor)*
///   factor     = number | '(' expression ')' | ('+' | '-') factor
private struct Parser {
  private let chars: [Character]
  private var pos: Int

  init(_ s: String) {
    self.chars = Array(s)
    self.pos = 0
  }

  var isAtEnd: Bool { pos >= chars.count }

  private var current: Character? {
    pos < chars.count ? chars[pos] : nil
  }

  private mutating func advance() { pos += 1 }

  mutating func parseExpression() -> Double? {
    guard var result = parseTerm() else { return nil }
    while let c = current, c == "+" || c == "-" {
      advance()
      guard let right = parseTerm() else { return nil }
      result = c == "+" ? result + right : result - right
    }
    return result
  }

  private mutating func parseTerm() -> Double? {
    guard var result = parseFactor() else { return nil }
    while let c = current, c == "*" || c == "/" {
      advance()
      guard let right = parseFactor() else { return nil }
      if c == "/" && right == 0 { return nil }
      result = c == "*" ? result * right : result / right
    }
    return result
  }

  private mutating func parseFactor() -> Double? {
    // Unary + or -
    if let c = current, c == "+" || c == "-" {
      advance()
      guard let value = parseFactor() else { return nil }
      return c == "-" ? -value : value
    }
    // Parenthesized expression
    if current == "(" {
      advance()
      guard let value = parseExpression() else { return nil }
      guard current == ")" else { return nil }
      advance()
      return value
    }
    // Number
    return parseNumber()
  }

  private mutating func parseNumber() -> Double? {
    let start = pos
    while let c = current, c.isNumber || c == "." {
      advance()
    }
    guard pos > start else { return nil }
    return Double(String(chars[start ..< pos]))
  }
}
