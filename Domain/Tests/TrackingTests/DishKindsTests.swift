import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods
private let matcher = FoodMatcher(search: FoodSearch(foods: table))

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
        "Sushi", [("salmon nigiri", 2), ("eel sushi", 1), ("tuna sashimi", 1), ("prawn roll", 3)],
        ["sushi 7"]
      ),
      ("salad", [("chicken", 1), ("carrot", 2)], ["chicken 1?", "carrot 2"]),
    ] as [(String, [(String, Int)], [String])])
  func aPhotoTriedOnTheModelShowsItsFoods(
    menuName: String, said: [(String, Int)], expected: [String]
  ) {
    #expect(shown(menuName, said) == expected)
  }

  /// A food that already says which of the kind it is would be counted twice.
  @Test(
    arguments: [
      ("sandwich", [("ham sandwich", 1), ("butter", 1)], ["ham sandwich 1"]),
      ("sandwich", [("cheese toastie", 1), ("cheese", 1)], ["cheese toastie 1"]),
      ("curry", [("butter chicken", 1), ("chicken", 1)], ["butter chicken 1"]),
      ("wrap", [("kebabs", 2), ("lettuce", 1)], ["kebabs 2"]),
      ("pasta", [("lasagne", 1), ("mince", 1)], ["lasagne 1"]),
    ] as [(String, [(String, Int)], [String])])
  func aFoodOfTheKindAlreadyListedTakesInTheParts(
    menuName: String, said: [(String, Int)], expected: [String]
  ) {
    #expect(shown(menuName, said) == expected)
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
    ("fried chips", "F007238"), ("deep fried chips", "F007238"), ("chicken cutlet", "F009790"),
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
