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
    guard fields.count == 2 else { return nil }
    return Kind(
      words: FoodSearch.words(fields[0]),
      choices: fields[1].split(separator: ", ").map(String.init))
  }

  /// The foods to ask which of them a seen one is, or nil where its name is not to be asked
  /// about. It is where the name ends in a kind of food, and either says no more than that or is
  /// no food the matcher knows.
  static func choices(for matched: MatchedFood) -> [String]? {
    guard !matched.seen.isCut else { return nil }
    let (cooked, plain) = FoodMatcher.essentials(of: matched.seen.name)
    guard let last = plain.last,
      let kind = bundled.first(where: { FoodMatcher.isOne(last, of: $0.words) })
    else { return nil }
    // Such as "roast chicken", which says which chicken it is although the roasting is mild.
    if let listed = EverydayFoods.named(cooked), kind.choices.contains(listed.name) { return nil }
    return plain.count == 1 || matched.food == nil ? kind.choices : nil
  }
}
