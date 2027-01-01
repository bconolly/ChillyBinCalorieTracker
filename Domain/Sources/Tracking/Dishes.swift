/// Dishes that are named whole. A model names one well as the main item and then lists its parts
/// as foods, but it can also name the wrong dish, so the name is taken only where the foods bear
/// it out.
enum Dishes {
  struct Dish: Sendable {
    /// A name in the everyday list, which the dish is listed by.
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

  /// The foods with the parts of the dish the menu names listed once, by its name. The list is
  /// as it was where that name is no dish, or none of the foods is a part of it. No food that is
  /// not a part is dropped.
  static func whole(_ foods: [SeenFood], menuName: String) -> [SeenFood] {
    guard let said = words(of: menuName),
      let dish = bundled.first(where: { isOne(said, of: $0.names) })
    else { return foods }
    let looked = foods.prefix(Rules.mostAnswerEntries)
    let parts = looked.indices.filter { isOne(looked[$0].name, of: dish.parts) }
    guard let first = parts.first else { return foods }
    var whole = foods
    let isListed = looked.contains { isOne($0.name, of: dish.names) }
    // From the last, so that the places before stay as they are.
    for place in parts.reversed() {
      whole.remove(at: place)
    }
    if !isListed {
      whole.insert(
        SeenFood(name: dish.name, count: count(of: dish, from: parts.map { foods[$0] })), at: first)
    }
    return whole
  }

  private static func count(of dish: Dish, from foods: [SeenFood]) -> Int {
    // Each held first, as a count may be any number at all.
    let counts = foods.filter { isOne($0.name, of: dish.counted) }
      .map { Rules.seenCounts.holding($0.count) }
    let count =
      dish.isSummed
      ? counts.reduce(0) { min($0 + $1, Rules.seenCounts.upperBound) } : counts.max() ?? 1
    return Rules.seenCounts.holding(count)
  }

  private static func isOne(_ name: String, of names: [[FoodSearch.Word]]) -> Bool {
    words(of: name).map { isOne($0, of: names) } ?? false
  }

  private static func isOne(_ said: [FoodSearch.Wanted], of names: [[FoodSearch.Word]]) -> Bool {
    names.contains { FoodSearch.isSame(said, $0) }
  }

  /// The words a name is compared by. Nil for a name cut short, which may have been any food.
  private static func words(of name: String) -> [FoodSearch.Wanted]? {
    let (kept, isLost) = SeenFoods.bounded(name)
    return isLost || kept.isEmpty
      ? nil : FoodMatcher.wholeWords(of: kept).map(FoodSearch.Wanted.whole)
  }
}
