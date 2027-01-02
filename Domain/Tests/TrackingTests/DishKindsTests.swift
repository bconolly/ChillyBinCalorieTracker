import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods
private let matcher = FoodMatcher(search: FoodSearch(foods: table))

private func listed(_ names: [String], _ menuName: String) -> [String] {
  let foods = names.map { SeenFood(name: $0, count: 1) }
  return SeenFood.listed(foods, showsFoodOrDrink: true, menuName: menuName).map(\.name)
}

/// What a photo shows after an answer: each food's name with its count, and "?" after one the
/// chooser is asked about.
private func shown(_ menuName: String, _ said: [(String, Int)]) -> [String] {
  let foods = said.map { SeenFood(name: $0.0, count: $0.1) }
  let listed = SeenFood.listed(foods, showsFoodOrDrink: true, menuName: menuName)
  return matcher.matched(SeenFoods(listed)).map { matched in
    let isAsked = FoodKinds.choices(for: matched) != nil
    #expect(isAsked || matched.food != nil, "\(matched.seen.name)")
    return "\(matched.seen.name) \(matched.seen.count)\(isAsked ? "?" : "")"
  }
}

struct DishKindsTests {
  @Test(
    arguments: [
      ("latte", [("coffee", 1)], ["latte 1"]),
      ("Flat White", [("coffee", 1), ("milk", 1)], ["flat white 1"]),
      ("cappuccino", [("coffee", 2)], ["cappuccino 2"]),
      ("sandwich", [("ham", 2)], ["sandwich 1?"]),
      ("sandwich", [("meat", 2), ("butter", 2)], ["sandwich 1?"]),
      ("Curry", [("chicken breast", 2), ("white rice", 1)], ["curry 1?", "white rice 1"]),
      ("pasta", [("spaghetti", 1), ("tomato sauce", 1)], ["pasta 1?"]),
      ("pasta", [("plain pasta", 1), ("tomato sauce", 1)], ["pasta 1?"]),
      ("wrap", [("chicken", 1), ("lettuce", 1), ("fries", 1)], ["wrap 1?", "fries 1"]),
      (
        "Fish and chips", [("fish and chips", 1), ("fries", 2), ("peas", 1), ("lemon", 1)],
        ["battered fish 1", "fries 2", "peas 1", "lemon 1"]
      ),
      (
        "Fish and chips", [("fried fish", 1), ("fried chips", 1)],
        ["fried fish 1", "fried chips 1"]
      ),
      (
        "Chicken cutlet", [("fried chicken cutlet", 1), ("fries", 1)],
        ["fried chicken cutlet 1", "fries 1"]
      ),
      (
        "Roast chicken", [("chicken breast", 1), ("carrot", 2), ("potato", 1)],
        ["roast chicken 1", "carrot 2", "potato 1"]
      ),
      ("Roasted chicken", [("chicken", 2)], ["roast chicken 1"]),
      (
        "Sushi", [("salmon nigiri", 2), ("eel sushi", 1), ("tuna sashimi", 1), ("prawn sushi", 3)],
        ["sushi 7"]
      ),
      ("salad", [("chicken", 1), ("carrot", 2)], ["chicken 1?", "carrot 2"]),
    ] as [(String, [(String, Int)], [String])])
  func aPhotoTriedOnTheModelShowsItsFoods(
    menuName: String, said: [(String, Int)], expected: [String]
  ) {
    #expect(shown(menuName, said) == expected)
  }

  /// A food that already says which of the kind it is would be counted twice, and what is beside
  /// it may be no part of it.
  @Test(
    arguments: [
      ("sandwich", ["ham sandwich", "butter"]), ("sandwich", ["cheese toastie", "cheese"]),
      ("curry", ["butter chicken", "lamb"]), ("curry", ["dhal", "chicken"]),
      ("wrap", ["kebabs", "lettuce"]), ("pasta", ["lasagne", "mince"]),
    ] as [(String, [String])])
  func aFoodOfTheKindAlreadyListedLeavesTheListAlone(menuName: String, said: [String]) {
    #expect(listed(said, menuName) == said)
  }

  /// Where its parts come after more foods than are read, the dish still takes the first part's
  /// place, so that it is read in their stead.
  @Test func theBareKindWordTakesThePlaceOfTheFirstPart() {
    let others = ["rice", "apple", "banana", "grapes", "milk", "tea", "coffee", "kiwi"]
    #expect(
      listed(["ham"] + others + ["sandwich"], "sandwich") == ["sandwich"] + others)
    #expect(listed(["toast", "sandwich", "avocado"], "sandwich") == ["sandwich"])
  }

  /// Toast with a thing on it is two foods that are right as they are.
  @Test func toastWithOneToppingIsNoSandwich() {
    for said in [
      ["toast", "avocado"], ["jam", "sourdough toast"], ["toast", "cheese", "coffee"],
    ] {
      #expect(listed(said, "sandwich") == said)
    }
    #expect(listed(["toast", "ham", "cheese"], "sandwich") == ["sandwich"])
    #expect(listed(["bread", "avocado"], "sandwich") == ["sandwich"])
  }

  @Test(arguments: [
    "toast", "white toast", "wholemeal toast", "multigrain toast", "sourdough toast",
  ])
  func toastIsAPartOfASandwich(toast: String) {
    #expect(listed([toast, "ham", "tomato"], "sandwich") == ["sandwich"])
  }

  @Test(arguments: [
    "macaroni", "ravioli", "linguine", "tagliatelle", "fusilli", "rigatoni", "tortellini",
  ])
  func eachShapeIsAPartOfPasta(shape: String) {
    #expect(listed([shape, "tomato sauce"], "pasta") == ["pasta"])
  }

  /// The pieces may be the ones already counted by name, so they are not added.
  @Test(arguments: [(2, [3, 4], 7), (9, [3, 4], 9), (3, [1, 1], 3), (.max, [1, 1], 20)])
  func sushiListedWithItsPiecesTakesTheLargerCount(named: Int, pieces: [Int], expected: Int) {
    let said = [
      SeenFood(name: "salmon nigiri", count: pieces[0]), SeenFood(name: "sushi", count: named),
      SeenFood(name: "eel sushi", count: pieces[1]), SeenFood(name: "edamame", count: 1),
    ]
    let result = SeenFood.listed(said, showsFoodOrDrink: true, menuName: "sushi")
    #expect(result == [SeenFood(name: "sushi", count: expected), said[3]])
  }

  /// A roll of a fish is more often a whole hand roll than one piece.
  @Test func aRollIsNoPieceOfSushi() {
    #expect(listed(["salmon roll", "tuna roll"], "sushi") == ["salmon roll", "tuna roll"])
  }

  /// As often as not it is a thigh on the bone, with no crumbs.
  @Test(arguments: ["chicken cutlet", "grilled chicken cutlet"])
  func aCutletNotSaidToBeCrumbedIsNoSchnitzel(name: String) {
    #expect(matcher.match(name)?.id != "F009790")
  }

  private static let endless = String(repeating: " ", count: 100_000)

  @Test func aLongNameIsNeitherAPieceNorChips() {
    let piece = ["salmon" + Self.endless + "nigiri"]
    #expect(listed(piece, "sushi") == piece)
    let chips = ["fish and chips", "fries" + Self.endless + "a"]
    #expect(listed(chips, "fish and chips") == chips)
  }

  /// With no chips listed the fish alone would leave them uncounted, so it is left to the person.
  @Test func fishAndChipsWithNoChipsBesideItIsLeftAsSaid() {
    let said = [SeenFood(name: "fish and chips", count: 1), SeenFood(name: "peas", count: 1)]
    for menuName in ["fish and chips", nil] {
      #expect(SeenFood.listed(said, showsFoodOrDrink: true, menuName: menuName) == said)
    }
    #expect(matcher.match("fish and chips") == nil)
  }

  @Test(arguments: [
    ("fried fish", "F003951"), ("deep fried fish", "F003951"), ("beer battered fish", "F003951"),
    ("fried chips", "F007238"), ("deep fried chips", "F007238"),
    ("fried chicken cutlet", "F009790"), ("crumbed chicken cutlet", "F009790"),
    ("crumbed chicken", "F009790"), ("crumbed chicken breast", "F009790"),
    ("fried chicken schnitzel", "F009790"), ("chicken katsu", "F009790"),
  ])
  func takesEachNewNameAsTheFoodMeant(name: String, id: String) {
    #expect(matcher.match(name)?.id == id)
  }

  @Test func noMoreThanEightFoodsAreRead() {
    let said = (1...20).map { SeenFood(name: "food \($0)", count: 1) }
    #expect(SeenFoods(said).foods.count == 8)
  }
}

struct DishKindsPropertyTests {
  @Test func onlyAFoodNamedWithItsChipsIsRenamedAndNothingIsDropped() {
    #expect(
      checkProperty(cases: 2000) { random in
        let heard = ["fish and chips", "fries", "hot chips", "peas", "fried fish"]
        let said = (0..<Int.random(in: 0...8, using: &random)).map { _ in
          let name =
            Bool.random(using: &random)
            ? heard.randomElement(using: &random)! : anyText(&random)
          return SeenFood(name: name, count: Int.random(in: .min ... .max, using: &random))
        }
        let result = SeenFood.listed(said, showsFoodOrDrink: true)
        let hasChips = said.contains { $0.name == "fries" || $0.name == "hot chips" }
        return result.count == said.count
          && zip(said, result).allSatisfy { before, after in
            let isRenamed = hasChips && before.name == "fish and chips"
            return after.count == before.count
              && after.name == (isRenamed ? "battered fish" : before.name)
          }
      })
  }
}
