import Foundation

enum BackspaceSwipeDeletionPolicy {
  static func shouldClearComposingInput(_ input: String?) -> Bool {
    guard let input = input else { return false }
    return !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  static func alphabeticInputDeleteCount(beforeInput: String?) -> Int {
    guard let beforeInput = beforeInput else { return 0 }

    var count = 0
    for character in beforeInput.reversed() {
      guard isAlphabeticInputCharacter(character) else { break }
      count += 1
    }
    return count
  }

  private static func isAlphabeticInputCharacter(_ character: Character) -> Bool {
    if character == "'" || character == "’" { return true }
    guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else {
      return false
    }
    return (65 ... 90).contains(scalar.value) || (97 ... 122).contains(scalar.value)
  }
}
