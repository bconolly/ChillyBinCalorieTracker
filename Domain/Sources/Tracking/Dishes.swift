/// Dishes that are named whole. A model names one well as the main item and then lists its parts
/// as foods, but it can also name the wrong dish, so the name is taken only where the foods bear
/// it out.
enum Dishes {
  enum Counted: String, Sendable {
    /// Eaten by the piece, such as sushi, so that every piece listed is one of it.
    case pieces
    /// One, unless a part that says only what kind of food it is was counted, as "pie" x2 is.
    case whole
  }

  struct Dish: Sendable {
    /// A name in the everyday list.
    let name: String
    let words: [FoodSearch.Word]
    /// The words of each food a model is likely to list as a part of it.
    let parts: [[FoodSearch.Word]]
    let counted: Counted
  }

  /// A line for each dish, as `Resources/dishes.txt` says.
  static let text = bundledList("dishes")

  static let bundled: [Dish] = listRows(text).compactMap { fields in
    guard fields.count == 3, let counted = Counted(rawValue: fields[2]) else { return nil }
    return Dish(
      name: fields[0], words: FoodSearch.words(fields[0]),
      parts: listNames(fields[1]).map { FoodSearch.words($0) }, counted: counted)
  }

  /// The foods with the parts of the dish the menu names listed once, by its name. The list is
  /// as it was where that name is no dish, or none of the foods is a part of it. No food that is
  /// not a part is dropped.
  static func whole(_ foods: [SeenFood], menuName: String) -> [SeenFood] {
    guard let said = words(of: menuName),
      let dish = bundled.first(where: { FoodSearch.isSame(said, $0.words) })
    else { return foods }
    let names = foods.prefix(Rules.mostAnswerEntries).map { words(of: $0.name) }
    let parts = names.indices.filter { place in
      names[place].map { name in dish.parts.contains { FoodSearch.isSame(name, $0) } } ?? false
    }
    guard let first = parts.first else { return foods }
    var whole = foods
    let isListed = names.contains { name in
      name.map { FoodSearch.isSame($0, dish.words) } ?? false
    }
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

  private static func count(of dish: Dish, from parts: [SeenFood]) -> Int {
    switch dish.counted {
    case .pieces:
      // Held at each step, as a count may be any number at all.
      parts.reduce(0) { total, part in
        min(total + Rules.seenCounts.holding(part.count), Rules.seenCounts.upperBound)
      }
    case .whole:
      Rules.seenCounts.holding(
        parts.filter { isKindAlone($0.name, of: dish) }.map(\.count).max() ?? 1)
    }
  }

  private static func isKindAlone(_ name: String, of dish: Dish) -> Bool {
    guard let said = words(of: name), said.count == 1 else { return false }
    return FoodKinds.isKind(said[0].typed, of: dish.name)
  }

  /// The words a name is compared by. Nil for a name cut short, which may have been any food.
  private static func words(of name: String) -> [FoodSearch.Wanted]? {
    let (kept, isLost) = SeenFoods.bounded(name)
    return isLost || kept.isEmpty
      ? nil : FoodMatcher.wholeWords(of: kept).map(FoodSearch.Wanted.whole)
  }
}
