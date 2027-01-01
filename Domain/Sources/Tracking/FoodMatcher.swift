import Foundation

/// A food seen in a picture, with the food of the table it was taken to be.
public struct MatchedFood: Equatable, Sendable {
  public let seen: SeenFoods.Food
  /// Nil when the table has none that is surely it.
  public let food: Food?
  /// What one of it is taken to be. Nil with no food.
  public let serve: FirstServe?
  /// What it may be, the likeliest first, where it was asked about again.
  var choices: [PhotoMeal.Choice] = []
}

/// Finds the food of the table that a recogniser's name means. A wrong one is worse than none, as
/// the person may not notice it. The names checked by hand come first, and any other is taken only
/// where the table leaves little room for doubt.
public struct FoodMatcher: Sendable {
  private let search: FoodSearch

  public init(search: FoodSearch) {
    self.search = search
  }

  public func matched(_ seen: SeenFoods) -> [MatchedFood] {
    seen.foods.map { seen in
      let found = seen.isCut ? nil : find(seen.name)
      return MatchedFood(seen: seen, food: found?.food, serve: found?.serve)
    }
  }

  /// The listed food for the name as it is, or else without its words of amount and filler, or
  /// else what `onlyLikely` finds for those. An id that no longer has the listed name is not taken.
  func match(_ name: String) -> Food? {
    find(name)?.food
  }

  /// The same, with what one of the food is taken to be.
  private func find(_ name: String) -> (food: Food, serve: FirstServe)? {
    let words = Self.spelled(name)
    // Only for the list, as the table itself says "roasted".
    let named = Self.listSpelled(words)
    if let listed = Self.listed(named, Self.trimmed(named)), let found = inTable(listed) {
      return found
    }
    return onlyLikely(Self.trimmed(words)).map {
      ($0, FirstServe(.serve($0.usualServe), isOnePiece: false))
    }
  }

  /// The food of a name that is in the list, with what one of it is taken to be. Nil where the
  /// name is not listed, or the table no longer has its food.
  func chosen(_ name: String) -> (food: Food, serve: FirstServe)? {
    EverydayFoods.named(Self.spelled(name)).flatMap(inTable)
  }

  /// The foods of an answer to which of `offered` a food is: only names exactly as offered, each
  /// food of the table once, and no more than are shown.
  func choices(_ answer: [String], of offered: [String]) -> [PhotoMeal.Choice] {
    var kept: [PhotoMeal.Choice] = []
    for name in answer where offered.contains(name) {
      guard kept.count < Rules.mostFoodChoices else { break }
      if let found = chosen(name), !kept.contains(where: { $0.food.id == found.food.id }) {
        kept.append(PhotoMeal.Choice(name: name, food: found.food, serve: found.serve))
      }
    }
    return kept
  }

  private func inTable(_ listed: EverydayFood) -> (food: Food, serve: FirstServe)? {
    guard let food = search.food(id: listed.id), food.name == listed.foodName else { return nil }
    return (food, listed.firstServe(of: food))
  }

  /// A name's words without amount, filler, shapes and cuts. One that is nothing but those, such as "a slice",
  /// keeps its last word, as that is then what it names.
  static func wholeWords(of name: String) -> [FoodSearch.Word] {
    let words = spelled(name)
    let trimmed = uncut(trimmed(words))
    return trimmed.isEmpty ? Array(words.suffix(1)) : trimmed
  }

  /// A name's words without amount, filler, shapes and cuts, as they still say how it was cooked,
  /// and then without cooking that changes its energy little too.
  static func essentials(
    of name: String
  ) -> (cooked: [FoodSearch.Word], plain: [FoodSearch.Word]) {
    let cooked = uncut(trimmed(listSpelled(spelled(name))))
    return (cooked, plain(cooked))
  }

  private static func spelled(_ name: String) -> [FoodSearch.Word] {
    FoodSearch.words(name).map { spellings[$0] ?? $0 }
  }

  private static func listSpelled(_ words: [FoodSearch.Word]) -> [FoodSearch.Word] {
    words.map { cookingSpellings[$0] ?? $0 }
  }

  private static func uncut(_ words: [FoodSearch.Word]) -> [FoodSearch.Word] {
    words.filter { !isOne($0, of: cuts) }
  }

  private static func plain(_ words: [FoodSearch.Word]) -> [FoodSearch.Word] {
    words.filter { !isOne($0, of: mildCooking) }
  }

  /// The name as said, or with fewer words: without amount and filler, then also without how it
  /// was cut, then also without cooking that changes its energy little.
  private static func listed(
    _ words: [FoodSearch.Word], _ trimmed: [FoodSearch.Word]
  ) -> EverydayFood? {
    let uncut = uncut(trimmed)
    return [words, trimmed, uncut, plain(uncut)].lazy.compactMap(EverydayFoods.named).first
  }

  /// A food in which every word is a whole word, that the words name: its whole first part is
  /// said, and so is the last word said, which in English says what a thing is. None where the
  /// foods holding the words are too far apart in energy to guess between.
  private func onlyLikely(_ words: [FoodSearch.Word]) -> Food? {
    guard let last = words.last.map(FoodSearch.Wanted.whole), !Self.isAskedAbout(words) else {
      return nil
    }
    let wanted = words.map(FoodSearch.Wanted.whole)
    let isSaid = { (word: FoodSearch.Word) in wanted.contains { $0.isWhole(word) } }
    let holding = search.wholeMatches(wanted).filter { Self.isAsEaten($0, isSaid) }
    let likely = holding.filter { entry in
      let kind = entry.parts[0]
      return kind.allSatisfy(isSaid) && kind.contains(where: last.isWhole)
    }
    // Every word of its name was said, so no other could be meant more.
    if let exact = likely.first(where: { $0.words.allSatisfy(isSaid) }) { return exact.food }
    let energies = holding.map(\.food.energyPer100g.kilojoules)
    guard let first = likely.first, let least = energies.min(), let most = energies.max(),
      most.isWithin(percent: Rules.mostMatchSpreadPercent, of: least)
    else { return nil }
    return first.food
  }

  /// Whether the words say only a kind that may be sweet or savoury, however it was cut or
  /// cooked, so that the person has to say which.
  private static func isAskedAbout(_ words: [FoodSearch.Word]) -> Bool {
    let kind = plain(uncut(words))
    return kind.count == 1 && isOne(kind[0], of: askedKinds)
  }

  /// Whether the food is not in a form that is bought rather than eaten, unless that was said.
  private static func isAsEaten(
    _ entry: FoodSearch.Entry, _ isSaid: (FoodSearch.Word) -> Bool
  ) -> Bool {
    let isCookedToEat = entry.parts[0].contains(where: cookedKinds.contains)
    return entry.words.allSatisfy { word in
      isSaid(word) || !(uneaten.contains(word) || (isCookedToEat && word == raw))
    }
  }

  /// Without numbers, filler, the shapes food is cut into, and what it is served in, as in "a
  /// glass of". A glass or a cup alone is kept, as in "glass noodles" and "cup cake".
  private static func trimmed(_ words: [FoodSearch.Word]) -> [FoodSearch.Word] {
    words.indices.compactMap { index in
      let word = words[index]
      let isNumber = word.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
      let isServedIn =
        index + 1 < words.count && words[index + 1] == of && isOne(word, of: containers)
      let isAmount = isNumber || isServedIn || filler.contains(word) || isOne(word, of: shapes)
      return isAmount ? nil : word
    }
  }

  /// Whether `word` is one of `list`, or its plural.
  static func isOne(_ word: FoodSearch.Word, of list: [FoodSearch.Word]) -> Bool {
    list.contains(where: FoodSearch.Wanted.whole(word).isWhole)
  }

  private static func list(_ words: String) -> [FoodSearch.Word] {
    FoodSearch.words(words)
  }

  private static let spellings = [list("yogurt")[0]: list("yoghurt")[0]]
  private static let cookingSpellings = [
    list("roasted")[0]: list("roast")[0], list("barbecued")[0]: list("bbq")[0],
    list("barbecue")[0]: list("bbq")[0],
  ]
  private static let askedKinds = list("pie")
  private static let of = list("of")[0]
  private static let filler = list("a an the some of fresh half one two three four")
  private static let shapes = list(
    "slice wedge piece stick fillet serve serving portion scoop handful")
  private static let cuts = list("sliced chopped diced")
  /// Never fried, battered, crumbed, mashed, dried or raw, which change the energy a lot.
  private static let mildCooking = list("cooked grilled roast baked boiled steamed bbq")
  private static let containers = list(
    "glass cup bowl mug can bottle plate tablespoon teaspoon tbsp tsp")
  private static let uneaten = list(
    "uncooked dry dried dehydrated powder concentrate concentrated condensed base")
  /// Kinds that are cooked before they are eaten.
  private static let cookedKinds = list(
    "bacon bean beef broccoli cauliflower chicken corn couscous egg fish lamb lentil meatball "
      + "noodle pasta pork potato prawn pumpkin quinoa rice salmon sausage turkey veal zucchini")
  private static let raw = list("raw")[0]
}
