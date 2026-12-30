import Foundation

/// Searches the food table as the person types. The words of every name are worked out once.
public struct FoodSearch: Sendable {
  private typealias Word = [UInt8]

  private struct Entry: Sendable {
    let food: Food
    /// The words of the name's comma-separated parts, the first of which says what the food is.
    let parts: [[Word]]
    let words: [Word]
    let hasEverydayServe: Bool
  }

  private let entries: [Entry]

  public init(foods: [Food]) {
    entries = foods.map { food in
      let parts = food.name.split(separator: ",").map { Self.words($0) }.filter { !$0.isEmpty }
      return Entry(
        food: food, parts: parts, words: parts.flatMap { $0 },
        hasEverydayServe: food.usualServe.label != "100 g")
    }
  }

  /// Every food in which each typed word starts a word of the name, the likeliest first.
  public func matches(_ text: String) -> [Food] {
    let typed = String(String.UnicodeScalarView(text.unicodeScalars.prefix(Rules.longestSearch)))
    let wanted = Set(Self.words(typed)).map(Self.forms)
    guard !wanted.isEmpty else { return [] }
    let found = entries.enumerated().compactMap { index, entry in
      let isMatch = wanted.allSatisfy { forms in
        entry.words.contains { Self.starts($0, withAnyOf: forms) }
      }
      // The table's own order is the source's classification, which puts the usual foods first:
      // cow's milk before goat's, a hen's egg before an emu's.
      return isMatch
        ? (rank: (Self.closeness(entry, wanted), entry.hasEverydayServe ? 0 : 1, index), entry.food)
        : nil
    }
    return found.sorted { $0.rank < $1.rank }.map(\.1)
  }

  /// How well a matching name fits what was typed. Lower is closer.
  private static func closeness(_ entry: Entry, _ wanted: [[Word]]) -> Int {
    let isTyped = { (word: Word) in wanted.contains { $0.contains(word) } }
    let isStarted = { (word: Word) in wanted.contains { starts(word, withAnyOf: $0) } }
    if entry.words.allSatisfy(isTyped) { return 0 }
    if entry.parts[0].allSatisfy(isTyped) { return 1 }
    if isTyped(entry.words[0]) { return 2 }
    if isStarted(entry.words[0]) { return 3 }
    // As in "Potato, chips".
    if entry.parts.dropFirst().contains(where: { isStarted($0[0]) }) { return 4 }
    return 5
  }

  private static func starts(_ word: Word, withAnyOf forms: [Word]) -> Bool {
    // `memcmp` rather than `starts(with:)`, which is several times slower in a debug build.
    forms.contains { word.count >= $0.count && memcmp(word, $0, $0.count) == 0 }
  }

  /// A typed word and the singulars it may stand for. Each singular is either an earlier stage of
  /// typing the word or is already offered at one, so that typing more never adds a match.
  private static func forms(of word: Word) -> [Word] {
    var forms = [word]
    var stem = word[...]
    if stem.count > 1, stem.last == UInt8(ascii: "s") {
      stem = stem.dropLast()
      forms.append(Array(stem))
    }
    // "tomatoe", "peache", "radishe", "boxe", "glasse"
    if ["oe", "che", "she", "xe", "sse"].contains(where: { stem.ends(with: $0.utf8) }) {
      forms.append(Array(stem.dropLast()))
    }
    // "berri", "berrie" for "berry"
    let base = stem.ends(with: "ie".utf8) ? stem.dropLast(2) : stem.dropLast()
    if base.count >= 2, stem.ends(with: "i".utf8) || stem.ends(with: "ie".utf8) {
      forms.append(base + [UInt8(ascii: "y")])
    }
    return forms
  }

  /// Lower-case words without accents. An apostrophe or accent does not end a word.
  private static func words(_ text: some StringProtocol) -> [Word] {
    let folded = String(text).folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    var words: [Word] = []
    var word: Word = []
    for scalar in folded.unicodeScalars {
      switch scalar.properties.generalCategory {
      case .nonspacingMark, .spacingMark, .enclosingMark:
        continue
      case _ where scalar == "'" || scalar == "’":
        continue
      case _ where scalar.properties.isAlphabetic || scalar.properties.numericType != nil:
        UTF8.encode(scalar) { word.append($0) }
      default:
        if !word.isEmpty { words.append(word) }
        word = []
      }
    }
    if !word.isEmpty { words.append(word) }
    return words
  }
}

extension BidirectionalCollection<UInt8> {
  fileprivate func ends(with suffix: String.UTF8View) -> Bool {
    reversed().starts(with: suffix.reversed())
  }
}
