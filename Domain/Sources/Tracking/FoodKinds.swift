/// Names that say only what kind of food is seen, such as "cake", and the foods each may be.
enum FoodKinds {
  struct Kind: Sendable {
    let words: [FoodSearch.Word]
    /// As the model is given them, each a name in the everyday list.
    let choices: [String]
  }

  /// A line for each kind, as `Resources/food-kinds.txt` says.
  static let text = bundledList("food-kinds")

  static let bundled: [Kind] = listRows(text).compactMap { fields in
    guard fields.count == 2, fields[0] != neverHeading else { return nil }
    return Kind(
      words: FoodSearch.words(fields[0]),
      choices: listNames(fields[1]))
  }

  /// Foods that end in a kind but that none of its choices is right for.
  static let neverAsked: [[FoodSearch.Word]] = listRows(text)
    .filter { $0.count == 2 && $0[0] == neverHeading }
    .flatMap { listNames($0[1]).map { FoodSearch.words($0) } }

  private static let neverHeading = "never asked about"

  /// Whether the words end in those of a food never asked about, each in either number.
  private static func isNeverAsked(_ words: [FoodSearch.Word]) -> Bool {
    neverAsked.contains { never in
      words.count >= never.count
        && zip(words.suffix(never.count), never).allSatisfy { FoodMatcher.isOne($0, of: [$1]) }
    }
  }

  /// Whether the word is that of a kind the food is one of, as "pie" is for "apple pie".
  static func isKind(_ word: FoodSearch.Word, of name: String) -> Bool {
    bundled.contains { $0.choices.contains(name) && FoodMatcher.isOne(word, of: $0.words) }
  }

  /// The foods to ask which of them a seen one is, or nil where its name is not to be asked
  /// about. It is where the name ends in a kind of food, and either says no more than that or is
  /// no food the matcher knows, unless none of the choices could be right.
  static func choices(for matched: MatchedFood) -> [String]? {
    guard !matched.seen.isCut else { return nil }
    let (cooked, plain) = FoodMatcher.essentials(of: matched.seen.name)
    guard !isNeverAsked(plain), let last = plain.last,
      let kind = bundled.first(where: { FoodMatcher.isOne(last, of: $0.words) })
    else { return nil }
    if saysWhich(cooked, of: kind, whereKindAloneIs: EverydayFoods.named([last])) { return nil }
    return plain.count == 1 || matched.food == nil ? kind.choices : nil
  }

  /// Whether the words are listed as a food that one of the choices is, and that the kind's word
  /// alone is not taken to be. Such as "bbq chicken", which is what "roast chicken" is, and which
  /// the mild cooking in it would otherwise leave as plain "chicken".
  private static func saysWhich(
    _ words: [FoodSearch.Word], of kind: Kind, whereKindAloneIs alone: EverydayFood?
  ) -> Bool {
    guard let listed = EverydayFoods.named(words), listed.id != alone?.id else { return false }
    return kind.choices.contains { EverydayFoods.named(FoodSearch.words($0))?.id == listed.id }
  }
}
