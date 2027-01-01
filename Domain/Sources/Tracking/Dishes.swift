/// Dishes that are named whole. A model names one well as the main item and then lists its parts
/// as foods, but it can also name the wrong dish, so the name is taken only where the foods bear
/// it out.
enum Dishes {
  enum Counted: Sendable {
    /// Eaten by the piece, such as sushi, so that every piece listed is one of it.
    case all
    /// The count of whichever of these parts is listed most, as "pie" x2 is two pies, and one
    /// where none is listed. The words of each.
    case parts([[FoodSearch.Word]])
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
    guard fields.count == 3 else { return nil }
    return Dish(
      name: fields[0], words: FoodSearch.words(fields[0]),
      parts: listNames(fields[1]).map { FoodSearch.words($0) }, counted: counted(fields[2]))
  }

  private static func counted(_ field: String) -> Counted {
    switch field {
    case "all": .all
    case "once": .parts([])
    default: .parts(listNames(field).map { FoodSearch.words($0) })
    }
  }

  /// The foods with the parts of the dish the menu names listed once, by its name. The list is
  /// as it was where that name is no dish, or none of the foods is a part of it. No food that is
  /// not a part is dropped.
  static func whole(_ foods: [SeenFood], menuName: String) -> [SeenFood] {
    guard let said = words(of: menuName),
      let dish = bundled.first(where: { FoodSearch.isSame(said, $0.words) })
    else { return foods }
    let looked = foods.prefix(Rules.mostAnswerEntries)
    let parts = looked.indices.filter { isOne(looked[$0].name, of: dish.parts) }
    guard let first = parts.first else { return foods }
    var whole = foods
    let isListed = looked.contains { isOne($0.name, of: [dish.words]) }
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
    switch dish.counted {
    case .all:
      // Held at each step, as a count may be any number at all.
      foods.reduce(0) { total, food in
        min(total + Rules.seenCounts.holding(food.count), Rules.seenCounts.upperBound)
      }
    case .parts(let counted):
      Rules.seenCounts.holding(
        foods.filter { isOne($0.name, of: counted) }.map(\.count).max() ?? 1)
    }
  }

  private static func isOne(_ name: String, of parts: [[FoodSearch.Word]]) -> Bool {
    words(of: name).map { said in parts.contains { FoodSearch.isSame(said, $0) } } ?? false
  }

  /// The words a name is compared by. Nil for a name cut short, which may have been any food.
  private static func words(of name: String) -> [FoodSearch.Wanted]? {
    let (kept, isLost) = SeenFoods.bounded(name)
    return isLost || kept.isEmpty
      ? nil : FoodMatcher.wholeWords(of: kept).map(FoodSearch.Wanted.whole)
  }
}
