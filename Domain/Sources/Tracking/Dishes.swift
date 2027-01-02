/// Dishes that are named whole. A model names one well as the main item and then lists its parts
/// as foods, but it can also name the wrong dish, so the name is taken only where the foods bear
/// it out.
enum Dishes {
  struct Dish: Sendable {
    /// What the dish is listed by: a name in the everyday list, or a kind of food.
    let name: String
    /// The words of that name and of the others it goes by.
    let names: [[FoodSearch.Word]]
    /// The words of each food a model is likely to list as a part of it.
    let parts: [[FoodSearch.Word]]
    /// The parts whose count is the dish's, as "pie" x2 is two pies: whichever of them is listed
    /// most, and one where none is. The words of each.
    let counted: [[FoodSearch.Word]]
    /// Whether the dish is eaten by the piece, such as sushi, so that those counts are added up.
    let isSummed: Bool
    /// The kind of food the dish is listed by, where its name says no more than that.
    var kind: FoodKinds.Kind? {
      FoodKinds.bundled.first { kind in kind.words.contains { [$0] == names.first } }
    }
  }

  /// A line for each dish, as `Resources/dishes.txt` says.
  static let text = bundledList("dishes")

  static let bundled: [Dish] = listRows(text).compactMap { fields in
    guard fields.count == 3 else { return nil }
    let names = listNames(fields[0])
    let isSummed = fields[2].hasPrefix(sumMark)
    let counted = isSummed ? String(fields[2].dropFirst(sumMark.count)) : fields[2]
    return names.first.map {
      Dish(
        name: $0, names: names.map { FoodSearch.words($0) },
        parts: listNames(fields[1]).map { FoodSearch.words($0) },
        counted: counted == "once" ? [] : listNames(counted).map { FoodSearch.words($0) },
        isSummed: isSummed)
    }
  }

  private static let sumMark = "sum of "
  /// What may follow the name of a piece's filling or topping, as in "eel sushi".
  private static let pieceForms = ["nigiri", "sushi", "sashimi"]
    .flatMap { FoodSearch.words($0) }

  /// A food that a model may name together with its chips, and what is left without them.
  private static let withChips = (names: ["fish and chips", "fish & chips"], rest: "battered fish")

  /// The foods with one that names chips as well listed as the rest alone, where chips are listed
  /// beside it, so that they are not counted twice. With none listed it stays as said, as the rest
  /// alone would leave the chips uncounted.
  static func withoutSides(_ foods: [SeenFood]) -> [SeenFood] {
    let looked = foods.prefix(Rules.mostAnswerEntries)
    let chips = EverydayFoods.named(FoodSearch.words("chips"))?.id
    guard looked.contains(where: { listedId($0.name) == chips }) else { return foods }
    let names = withChips.names.map { FoodSearch.words($0) }
    var apart = foods
    for place in looked.indices where isOne(looked[place].name, of: names) {
      apart[place] = SeenFood(name: withChips.rest, count: looked[place].count)
    }
    return apart
  }

  private static func listedId(_ name: String) -> String? {
    keptName(name).flatMap { EverydayFoods.named(FoodMatcher.essentials(of: $0).plain)?.id }
  }

  /// The foods with the parts of the dish the menu names listed once, by its name. The list is
  /// as it was where that name is no dish, or none of the foods is a part of it. No food that is
  /// not a part is dropped. A kind also leaves the list as it was where a food already says which
  /// of the kind it is. A kind that takes in parts, listed by its bare word or not, carries the
  /// list as it was, for where it is given no such food.
  static func whole(_ foods: [SeenFood], menuName: String) -> [SeenFood] {
    guard let said = words(of: menuName),
      let dish = bundled.first(where: { isOne(said, of: $0.names) })
    else { return foods }
    let looked = foods.prefix(Rules.mostAnswerEntries)
    let parts = looked.indices.filter { isPart(looked[$0].name, of: dish) }
    guard let first = parts.first else { return foods }
    let listed = looked.indices.first { isOne(looked[$0].name, of: dish.names) }
    if let kind = dish.kind {
      let saysWhich = looked.contains { food in
        !isPart(food.name, of: dish) && !isOne(food.name, of: dish.names)
          && isOne(food.name, ofKind: kind)
      }
      let names = parts.map { looked[$0].name }
      if saysWhich || listed == nil && isToastWithATopping(names, in: dish) { return foods }
      return gathered(foods, taking: parts, and: listed, as: dish)
    }
    var whole = foods
    // The pieces may be the ones already counted by the name, so they are not added to it.
    if dish.isSummed, let listed {
      let pieces = count(of: dish, from: parts.map { foods[$0] })
      whole[listed] = SeenFood(
        name: foods[listed].name, count: max(Rules.seenCounts.holding(foods[listed].count), pieces))
    }
    // From the last, so that the places before stay as they are.
    for place in parts.reversed() {
      whole.remove(at: place)
    }
    if listed == nil {
      let counted = count(of: dish, from: parts.map { foods[$0] })
      whole.insert(SeenFood(name: dish.name, count: counted), at: first)
    }
    return whole
  }

  /// The foods with a kind's parts, and its bare word where that is listed, as one food in the
  /// first of their places, so that it is read wherever any of them was.
  private static func gathered(
    _ foods: [SeenFood], taking parts: [Int], and listed: Int?, as dish: Dish
  ) -> [SeenFood] {
    let counted = count(of: dish, from: parts.map { foods[$0] })
    var one = listed.map { foods[$0] } ?? SeenFood(name: dish.name, count: counted)
    one.ungathered = foods
    let taken = Set(parts + [listed].compactMap(\.self))
    var kept = foods.indices.filter { !taken.contains($0) }.map { foods[$0] }
    // Every place before the first taken is kept, so it is the same place among those.
    kept.insert(one, at: taken.min() ?? kept.endIndex)
    return kept
  }

  /// Toast with one thing on it is two foods that are right as they are.
  private static func isToastWithATopping(_ parts: [String], in dish: Dish) -> Bool {
    let toast = FoodSearch.words("toast")
    let isToast = parts.map { name in
      keptName(name).map { FoodMatcher.wholeWords(of: $0).suffix(1) == toast[...] } ?? false
    }
    return dish.name == "sandwich" && parts.count == 2 && isToast.filter(\.self).count == 1
  }

  private static func count(of dish: Dish, from foods: [SeenFood]) -> Int {
    // Each held first, as a count may be any number at all.
    let counts = foods.filter { isCounted($0.name, of: dish) }
      .map { Rules.seenCounts.holding($0.count) }
    let count =
      dish.isSummed
      ? counts.reduce(0) { min($0 + $1, Rules.seenCounts.upperBound) } : counts.max() ?? 1
    return Rules.seenCounts.holding(count)
  }

  private static func isPart(_ name: String, of dish: Dish) -> Bool {
    isOne(name, of: dish.parts) || dish.isSummed && isCounted(name, of: dish)
  }

  private static func isCounted(_ name: String, of dish: Dish) -> Bool {
    if isOne(name, of: dish.counted) { return true }
    guard dish.isSummed, let words = keptName(name).map({ FoodMatcher.wholeWords(of: $0) }),
      words.count > 1, let last = words.last, FoodMatcher.isOne(last, of: pieceForms)
    else { return false }
    let before = words.dropLast().map(FoodSearch.Wanted.whole)
    return isOne(before, of: dish.counted)
  }

  /// Whether the food already says which of the kind it is, or ends in the kind's word.
  private static func isOne(_ name: String, ofKind kind: FoodKinds.Kind) -> Bool {
    if isOne(name, of: kind.choices.map { FoodSearch.words($0) }) { return true }
    let last = keptName(name).flatMap { FoodMatcher.wholeWords(of: $0).last }
    return last.map { FoodMatcher.isOne($0, of: kind.words) } ?? false
  }

  private static func isOne(_ name: String, of names: [[FoodSearch.Word]]) -> Bool {
    words(of: name).map { isOne($0, of: names) } ?? false
  }

  private static func isOne(_ said: [FoodSearch.Wanted], of names: [[FoodSearch.Word]]) -> Bool {
    names.contains { FoodSearch.isSame(said, $0) }
  }

  /// The words a name is compared by. Nil for a name cut short, which may have been any food.
  private static func words(of name: String) -> [FoodSearch.Wanted]? {
    keptName(name).map { FoodMatcher.wholeWords(of: $0).map(FoodSearch.Wanted.whole) }
  }

  /// The name cut to the longest that is read. Nil where that loses words, or there are none.
  private static func keptName(_ name: String) -> String? {
    let (kept, isLost) = SeenFoods.bounded(name)
    return isLost || kept.isEmpty ? nil : kept
  }
}
