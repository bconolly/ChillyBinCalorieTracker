import Foundation

/// A food seen in a picture, with the food of the table it was taken to be.
public struct MatchedFood: Equatable, Sendable {
  public let seen: SeenFoods.Food
  /// Nil when the table has none that is surely it.
  public let food: Food?
}

/// Finds the food of the table that a recogniser's name means. A wrong one is worse than none, as
/// the person may not notice it, so a food is taken only when every word of the name is a whole
/// word of it, and the name says what the food is.
public struct FoodMatcher: Sendable {
  private let search: FoodSearch

  public init(search: FoodSearch) {
    self.search = search
  }

  public func matched(_ seen: SeenFoods) -> [MatchedFood] {
    seen.foods.map { MatchedFood(seen: $0, food: $0.isCut ? nil : match($0.name)) }
  }

  /// The likeliest food for `name`. When there is none, words that the table may well lack are
  /// left out, those that change the food least first, and it is tried again.
  public func match(_ name: String) -> Food? {
    var words = FoodSearch.words(name).map { Self.spellings[$0] ?? $0 }
    var tried = 0
    for droppable in [[], Self.filler, Self.cooking, Self.colours] {
      words.removeAll { Self.isOne($0, of: droppable) }
      guard words.count != tried else { continue }
      tried = words.count
      if let food = likeliest(words) { return food }
    }
    return nil
  }

  private func likeliest(_ words: [FoodSearch.Word]) -> Food? {
    // A kind of food, such as "sauce" or "red sauce", does not say which one.
    let vague = Self.kinds + Self.filler + Self.cooking + Self.colours
    if words.contains(where: { Self.isOne($0, of: Self.kinds) }),
      words.allSatisfy({ Self.isOne($0, of: vague) })
    {
      return nil
    }
    let wanted = Set(words).map(FoodSearch.Wanted.whole)
    let found = search.wholeMatches(wanted).enumerated().compactMap { order, food in
      Self.naming(food, wanted).map { (rank: (-$0, Self.isAsEaten(food) ? 0 : 1, order), food) }
    }
    return found.min { $0.rank < $1.rank }?.1
  }

  /// How many words of the first part of the food's name were said, which is what the food is,
  /// or nil when the words do not name it.
  private static func naming(_ food: Food, _ wanted: [FoodSearch.Wanted]) -> Int? {
    let parts = food.name.split(separator: ",").map { alternatives(String($0)) }
    let isSaid = { (word: FoodSearch.Word) in wanted.contains { $0.isWhole(word) } }
    let said = { (part: [[FoodSearch.Word]]) in
      part.first { !$0.isEmpty && $0.allSatisfy(isSaid) }?.count
    }
    // An off-cut, meat from the deli and the like is not what is meant unless it is said.
    for part in parts.dropFirst() {
      for words in part where offCuts.contains(words) || words.first == deli {
        guard words.allSatisfy(isSaid) || isSaid(deli) else { return nil }
      }
    }
    if let first = parts.first, let count = said(first) {
      // Where the first part is only a kind, the rest has to be said part by part, or "salad
      // dressing" would be a salad with dressing added.
      let whole = parts.flatMap { $0 }.filter { $0.allSatisfy(isSaid) }.flatMap { $0 }
      let isKind = first.contains { $0.allSatisfy { isOne($0, of: kinds) } }
      guard !isKind || wanted.allSatisfy({ whole.contains(where: $0.isWhole) }) else { return nil }
      return count
    }
    // As in "Potato, hash brown".
    guard let first = parts.first?.first, unsaid.contains(first),
      parts.dropFirst().contains(where: { said($0) != nil })
    else { return nil }
    return 0
  }

  /// The ways one part of a name can be said, as in "Sandwich or roll" and "Cheese, fetta (feta)".
  private static func alternatives(_ part: String) -> [[FoodSearch.Word]] {
    part.replacing("(", with: " or ").replacing(")", with: "").split(separator: " or ")
      .map { FoodSearch.words($0).filter { !unsaidInAPart.contains($0) } }
  }

  /// Whether the food is as it is eaten, rather than as it is bought or in a less usual form.
  private static func isAsEaten(_ food: Food) -> Bool {
    let parts = food.name.split(separator: ",").map { FoodSearch.words($0) }
    let isCookedToEat = parts.first?.contains(where: cookedKinds.contains) ?? false
    return !parts.contains { part in
      part.contains(where: unusual.contains) || (isCookedToEat && part.contains(raw))
        || dry.contains { part.suffix($0.count).elementsEqual($0) }
    }
  }

  /// Whether `word` is one of `list`, or its singular or plural.
  private static func isOne(_ word: FoodSearch.Word, of list: [FoodSearch.Word]) -> Bool {
    list.contains(where: FoodSearch.Wanted.whole(word).isWhole)
  }

  private static func list(_ words: String) -> [FoodSearch.Word] {
    FoodSearch.words(words)
  }

  private static let spellings = [list("yogurt")[0]: list("yoghurt")[0]]
  private static let filler = list("a an the some of")
  private static let cooking = list(
    "grilled steamed boiled baked roasted roast fried cooked barbecued bbq poached sliced chopped "
      + "fresh plain hot homemade")
  private static let colours = list("white brown red green yellow")
  /// Kinds of food so unlike one another that the first listed would be a guess.
  private static let kinds = list(
    "sauce meat vegetable fruit salad soup curry pizza sandwich cake chip biscuit cookie cereal "
      + "muffin dumpling sushi taco wrap quiche risotto food drink meal")
  /// First parts of a name that people leave out, as in "steak" for "Beef, steak".
  private static let unsaid = [
    "beef", "bread", "cheese", "dip", "fish", "melon", "nut", "potato",
    "salad", "soft drink",
  ].map(list)
  /// As in "Pasta dish", "greek style" and "cola flavour".
  private static let unsaidInAPart = list("dish style flavour")
  private static let offCuts = [list("skin"), list("separable fat"), list("cheek"), list("kebab")]
  private static let deli = list("deli")[0]
  /// Kinds that are cooked before they are eaten.
  private static let cookedKinds = list(
    "bacon bean beef broccoli cauliflower chicken corn couscous egg fish lamb lentil meatball "
      + "mushroom noodle pasta pea pork potato prawn pumpkin quinoa rice salmon sausage tuna turkey "
      + "veal zucchini")
  private static let raw = list("raw")[0]
  /// Forms of a food that are not what is meant unless they are said.
  private static let unusual = list(
    "uncooked dehydrated powder pickled filled native chips chain reduced")
  private static let dry = [list("dry"), list("dry mix")]
}
