import Foundation

/// Searches the food table as the person types. The words of every name are worked out once.
public struct FoodSearch: Sendable {
  typealias Word = [UInt8]

  struct Entry: Sendable {
    let food: Food
    /// The words of the name's comma-separated parts, the first of which says what the food is.
    let parts: [[Word]]
    let words: [Word]
    /// The words without those that say what the food is made with or without.
    let said: [Word]
    let hasEverydayServe: Bool
  }

  private let entries: [Entry]

  public init(foods: [Food]) {
    entries = foods.map { food in
      let parts = food.name.split(separator: ",").map { Self.words($0) }.filter { !$0.isEmpty }
      return Entry(
        food: food, parts: parts, words: parts.flatMap { $0 }, said: parts.flatMap(Self.said),
        hasEverydayServe: food.hasEverydayServe)
    }
  }

  /// How many foods are searched.
  public var count: Int { entries.count }

  /// The food with this id, if the table has it.
  func food(id: String) -> Food? { entries.first { $0.food.id == id }?.food }

  /// As in "no added dressing", "without milk" and "cooked with coconut milk".
  private static func said(_ part: [Word]) -> ArraySlice<Word> {
    part.prefix { !["no", "with", "without"].contains(String(decoding: $0, as: UTF8.self)) }
  }

  /// What one typed word finds: any word it starts, and any word that is a singular of it. A
  /// singular has to be the whole word, or "cos" would find everything that starts with "co".
  struct Wanted: Sendable {
    let typed: Word
    let singulars: [Word]
    /// The words the typed one is a singular of, when only whole words count. Nil when the
    /// start of a word is enough.
    let plurals: [Word]?

    /// A word that only a whole word matches, or its singular or plural.
    static func whole(_ typed: Word) -> Wanted {
      Wanted(
        typed: typed, singulars: FoodSearch.singulars(of: typed),
        plurals: FoodSearch.plurals(of: typed))
    }

    func isWhole(_ word: Word) -> Bool {
      word == typed || singulars.contains(word) || plurals?.contains(word) == true
    }

    func starts(_ word: Word) -> Bool {
      // `memcmp` rather than `starts(with:)` or `==`, which are slower in a debug build.
      let isSame = { (other: Word) in
        word.count == other.count && memcmp(word, other, other.count) == 0
      }
      if let plurals {
        return isSame(typed) || singulars.contains(where: isSame) || plurals.contains(where: isSame)
      }
      return word.count >= typed.count && memcmp(word, typed, typed.count) == 0
        || singulars.contains(where: isSame)
    }
  }

  /// Whether these are the same words in the same order, each in the singular or the plural.
  /// The said ones are given as whole words, so that they are worked out once for a whole list.
  static func isSame(_ said: [Wanted], _ listed: [Word]) -> Bool {
    said.count == listed.count && zip(said, listed).allSatisfy { $0.isWhole($1) }
  }

  /// Every food in which each typed word finds a word of the name, the likeliest first.
  public func matches(_ text: String) -> [Food] {
    let typed = String(String.UnicodeScalarView(text.unicodeScalars.prefix(Rules.longestSearch)))
    return ranked(
      Set(Self.words(typed)).map {
        Wanted(typed: $0, singulars: Self.singulars(of: $0), plurals: nil)
      }
    ).map(\.food)
  }

  /// Every food in which each of `wanted` is a whole word of the name, in the order of `matches`.
  func wholeMatches(_ wanted: [Wanted]) -> [Entry] { ranked(wanted) }

  /// The words that `singulars` gives this one for.
  private static func plurals(of word: Word) -> [Word] {
    let s = UInt8(ascii: "s")
    let es = [UInt8(ascii: "e"), s]
    return [word + [s], word + es, word.dropLast() + [UInt8(ascii: "i")] + es]
      .filter { singulars(of: $0).contains(word) }
  }

  private func ranked(_ wanted: [Wanted]) -> [Entry] {
    guard !wanted.isEmpty else { return [] }
    let found = entries.enumerated().compactMap { index, entry in
      // A plain loop: this runs for every food, and walking a set generically is slow in a debug
      // build.
      var isMatch = true
      for wanted in wanted where isMatch {
        let words = wanted.plurals == nil ? entry.words : entry.said
        isMatch = words.contains(where: wanted.starts)
      }
      // The table's own order is the source's classification, which puts the usual foods first:
      // cow's milk before goat's, a hen's egg before an emu's.
      return isMatch
        ? (rank: (Self.closeness(entry, wanted), entry.hasEverydayServe ? 0 : 1, index), entry)
        : nil
    }
    return found.sorted { $0.rank < $1.rank }.map(\.1)
  }

  /// How well a matching name fits what was typed. Lower is closer.
  private static func closeness(_ entry: Entry, _ wanted: [Wanted]) -> Int {
    let isTyped = { (word: Word) in wanted.contains { $0.isWhole(word) } }
    let isStarted = { (word: Word) in wanted.contains { $0.starts(word) } }
    if entry.words.allSatisfy(isTyped) { return 0 }
    if entry.parts[0].allSatisfy(isTyped) { return 1 }
    if isTyped(entry.words[0]) { return 2 }
    if isStarted(entry.words[0]) { return 3 }
    // As in "Potato, chips".
    if entry.parts.dropFirst().contains(where: { isStarted($0[0]) }) { return 4 }
    return 5
  }

  /// The singulars a typed word may stand for. Each is either an earlier stage of typing the word
  /// or is already offered at one, so that typing more never adds a match.
  private static func singulars(of word: Word) -> [Word] {
    var singulars: [Word] = []
    var stem = word[...]
    if stem.count > 1, stem.last == UInt8(ascii: "s") {
      stem = stem.dropLast()
      singulars.append(Array(stem))
    }
    // "tomatoe", "peache", "radishe", "boxe", "glasse"
    if ["oe", "che", "she", "xe", "sse"].contains(where: { stem.ends(with: $0.utf8) }) {
      singulars.append(Array(stem.dropLast()))
    }
    // "berri", "berrie" for "berry"
    let base = stem.ends(with: "ie".utf8) ? stem.dropLast(2) : stem.dropLast()
    if base.count >= 2, stem.ends(with: "i".utf8) || stem.ends(with: "ie".utf8) {
      singulars.append(base + [UInt8(ascii: "y")])
    }
    return singulars
  }

  /// Lower-case words without accents. An apostrophe or accent does not end a word.
  static func words(_ text: some StringProtocol) -> [Word] {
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
