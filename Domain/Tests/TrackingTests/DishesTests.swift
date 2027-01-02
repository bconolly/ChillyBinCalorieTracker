import TestSupport
import Testing

@testable import Tracking

private func foods(_ names: [String]) -> [SeenFood] {
  names.map { SeenFood(name: $0, count: 1) }
}

private func listed(_ names: [String], _ menuName: String?) -> [String] {
  SeenFood.listed(foods(names), showsFoodOrDrink: true, menuName: menuName).map(\.name)
}

struct DishesTests {
  @Test(
    arguments: [
      (
        "Greek salad", ["feta", "tomato", "cucumber", "olives", "bread"],
        ["greek salad", "bread"]
      ),
      ("Sushi", ["salmon", "crab", "tuna", "eel"], ["sushi"]),
      ("Pad Thai", ["noodles"], ["pad thai"]),
      ("Spaghetti Bolognese", ["spaghetti", "tomato sauce"], ["spaghetti bolognese"]),
      ("Pavlova", ["strawberry", "blueberry", "coffee"], ["pavlova", "coffee"]),
      ("fried rice", ["rice", "carrot", "pea", "egg"], ["fried rice"]),
      ("Green curry", ["curry", "rice"], ["green curry", "rice"]),
      (
        "caesar salad", ["chicken breast", "lettuce", "croutons"],
        ["chicken breast", "caesar salad"]
      ),
      ("a cheesecake", ["ice cream", "a slice of cake", "2 slices"], ["ice cream", "cheesecake"]),
      ("cheesecakes", ["a slice"], ["cheesecake"]),
    ] as [(String, [String], [String])])
  func aDishTakesThePlaceOfItsParts(menuName: String, said: [String], expected: [String]) {
    #expect(listed(said, menuName) == expected)
  }

  @Test(
    arguments: [
      ("Spaghetti Carbonara", ["spaghetti", "bacon"], ["carbonara"]),
      ("pasta bolognese", ["pasta", "mince"], ["spaghetti bolognese"]),
      ("Beef lasagne", ["pasta", "beef mince"], ["lasagne"]),
      ("Mac and cheese", ["macaroni", "cheese sauce"], ["macaroni cheese"]),
      ("lasagna", ["lasagna", "cheese"], ["lasagna"]),
      ("Thai green curry", ["curry", "rice"], ["green curry", "rice"]),
      ("sushi", ["nigiri", "squid", "white fish", "shellfish"], ["sushi"]),
      (
        "greek salad", ["cherry tomatoes", "sliced cucumber", "kalamata olives", "diced feta"],
        ["greek salad"]
      ),
      (
        "caesar salad", ["romaine lettuce", "boiled egg", "grated parmesan", "chopped bacon"],
        ["caesar salad"]
      ),
    ] as [(String, [String], [String])])
  func aDishIsKnownByItsOtherNamesAndItsPartsHoweverCut(
    menuName: String, said: [String], expected: [String]
  ) {
    #expect(listed(said, menuName) == expected)
  }

  /// A roll may be one piece or a whole roll cut up, so the person is asked about it.
  @Test func aSushiRollIsNoPartOfSushi() throws {
    let matcher = FoodMatcher(search: FoodSearch(foods: try FoodTable.bundled().foods))
    #expect(listed(["sushi roll"], "sushi") == ["sushi roll"])
    #expect(listed(["salmon", "sushi roll"], "sushi") == ["sushi", "sushi roll"])
    #expect(matcher.match("sushi roll") == nil)
  }

  /// A wrong menu name has none of the foods among its parts, or is no dish.
  @Test(
    arguments: [
      ("burger", ["burger"]), ("burger", ["meat pie"]), ("omelette", ["bacon", "eggs"]),
      ("caesar salad", ["meat pie"]), ("sushi", ["salmon bagel", "sushi rice cake"]),
      ("green curry", ["green beans and curry"]), ("chicken curry", ["curry"]),
      ("sushi", ["vegetables"]), ("apple pie", ["meat pie"]),
      ("", ["curry"]), ("a slice of", ["cake"]),
      (String(repeating: "sushi ", count: 100_000), ["salmon"]),
    ] as [(String, [String])])
  func aNameThatIsNotTrustedChangesNothing(menuName: String, said: [String]) {
    #expect(listed(said, menuName) == said)
  }

  @Test func aFoodWhoseNameWasCutIsNoPart() {
    let long = "rice" + String(repeating: " ", count: 100_000) + "pudding"
    #expect(listed([long], "fried rice") == [long])
  }

  @Test func withNoMenuNameTheListStands() {
    #expect(listed(["curry", "rice"], nil) == ["curry", "rice"])
    #expect(SeenFood.listed(foods(["curry"]), showsFoodOrDrink: true) == foods(["curry"]))
  }

  @Test func nothingIsListedWhereNoFoodIsShown() {
    let none = SeenFood.listed(foods(["curry"]), showsFoodOrDrink: false, menuName: "green curry")
    #expect(none.isEmpty)
  }

  @Test func aDishAlreadyListedKeepsItsPlaceAndCount() {
    let said = [
      SeenFood(name: "feta", count: 3), SeenFood(name: "bread", count: 2),
      SeenFood(name: "Greek salads", count: 2), SeenFood(name: "olives", count: 5),
    ]
    let result = SeenFood.listed(said, showsFoodOrDrink: true, menuName: "greek salad")
    #expect(result == [said[1], said[2]])
  }

  /// Rice and seaweed are what the pieces are made with, and no pieces of their own.
  @Test(
    arguments: [
      (["salmon", "tuna"], [2, 3], 5),
      (["rice", "salmon", "seaweed", "tuna"], [1, 2, 1, 3], 5),
      (["salmon", "tuna"], [Int.max, Int.max], 20), (["rice", "tuna"], [6, 2], 2),
      (["sushi rice", "seaweed", "nori", "salmon"], [9, 9, 9, 1], 1), (["nigiri"], [Int.max], 20),
      (["rice", "seaweed"], [4, 4], 1),
    ] as [([String], [Int], Int)])
  func sushiIsTheSumOfItsToppings(names: [String], counts: [Int], expected: Int) {
    let said = zip(names, counts).map { SeenFood(name: $0, count: $1) }
    let result = SeenFood.listed(said, showsFoodOrDrink: true, menuName: "sushi")
    #expect(result == [SeenFood(name: "sushi", count: expected)])
  }

  @Test(
    arguments: [
      ("apple pie", ["pie", "apple"], [1, 6], 1), ("apple pie", ["pie", "apple"], [2, 6], 2),
      ("cheesecake", ["a slice of cake"], [2], 2), ("green curry", ["curry"], [1], 1),
      ("apple pie", ["pies", "cake"], [2, 3], 2), ("apple pie", ["pie"], [Int.max], 20),
      ("apple pie", ["pie"], [Int.min], 1), ("cheesecake", ["slice", "cream cheese"], [3, 4], 3),
      ("ramen", ["egg", "pork"], [2, 6], 1), ("ramen", ["noodle soup"], [4], 1),
      ("green curry", ["chicken"], [3], 1),
      ("butter chicken", ["chicken"], [3], 1),
      ("butter chicken", ["curry", "chicken"], [2, 3], 2),
      ("pad thai", ["noodles"], [6], 1), ("carbonara", ["pasta", "spaghetti"], [2, 2], 1),
      ("apple pie", ["pastry"], [3], 1), ("greek salad", ["salads", "olives"], [2, 9], 2),
      ("cheesecake", ["cake", "pie"], [2, 3], 3), ("tiramisu", ["2 slices"], [3], 3),
    ] as [(String, [String], [Int], Int)])
  func anyOtherDishTakesOnlyTheCountOfItsCountedParts(
    menuName: String, names: [String], counts: [Int], expected: Int
  ) {
    let said = zip(names, counts).map { SeenFood(name: $0, count: $1) }
    let result = SeenFood.listed(said, showsFoodOrDrink: true, menuName: menuName)
    #expect(result == [SeenFood(name: menuName, count: expected)])
  }

  /// Served beside the dish as often as in it.
  @Test(arguments: [
    ("nachos", "corn chips", ["guacamole", "avocado", "sour cream", "mince", "beef mince"]),
    ("cheesecake", "cake", ["biscuit"]),
  ])
  func aFoodOftenServedBesideADishIsNoPartOfIt(menuName: String, part: String, beside: [String]) {
    #expect(listed([part] + beside, menuName) == [menuName] + beside)
  }

  /// A kind's bare word takes in the parts around another food, and moves ahead of that food.
  @Test func aKindsBareWordMovesToTheFirstOfItsPartsPastAnotherFood() {
    let said = [
      "lettuce", "chicken breast", "cheese", "curry", "chicken breast", "\u{4CD59}", "unicorn",
    ]
    #expect(listed(said, "curry") == ["lettuce", "curry", "cheese", "\u{4CD59}", "unicorn"])
  }

  @Test func onlyTheFirstEntriesAreLookedAt() {
    let others = Array(repeating: "bread", count: Rules.mostAnswerEntries)
    #expect(listed(others + ["salmon"], "sushi") == others + ["salmon"])
    #expect(listed(["salmon"] + others + ["tuna"], "sushi") == ["sushi"] + others + ["tuna"])
  }

  @Test func everyDishIsAnEverydayNameWhoseFoodIsInTheTableAndNoPartOfItself() throws {
    let matcher = FoodMatcher(search: FoodSearch(foods: try FoodTable.bundled().foods))
    let lines = Dishes.text.split(separator: "\n").filter { !$0.hasPrefix("#") }
    #expect(Dishes.bundled.count == lines.count)
    #expect(Dishes.bundled.count == 29)
    let kinds = FoodKinds.bundled.flatMap(\.words)
    for dish in Dishes.bundled {
      // A kind is asked about again, and any other dish has its food straight away.
      if !kinds.contains(where: { [$0] == FoodSearch.words(dish.name) }) {
        #expect(EverydayFoods.bundled.contains { $0.name == dish.name }, "\(dish.name)")
        #expect(matcher.chosen(dish.name) != nil, "\(dish.name)")
      }
      #expect(!dish.parts.isEmpty, "\(dish.name)")
      #expect(dish.counted.allSatisfy { dish.parts.contains($0) }, "\(dish.name)")
      // Another name that were a part too would have the dish taken out with its parts.
      for other in dish.names {
        let words = other.map(FoodSearch.Wanted.whole)
        #expect(!dish.parts.contains { FoodSearch.isSame(words, $0) }, "\(dish.name)")
        #expect(Dishes.bundled.filter { $0.names.contains(other) }.count == 1, "\(dish.name)")
      }
    }
  }
}

/// Parts of some dish or other, dishes, and foods that are part of none.
private let heard = [
  "curry", "rice", "noodles", "salmon", "egg", "cheese", "cake", "slices", "lettuce", "tomatoes",
  "sushi", "green curry", "bread", "coffee", "ice cream", "meat pie", "chicken breast", "unicorn",
  "ham", "ham sandwich", "kebab", "chicken curry", "milk",
]

struct DishesPropertyTests {
  private static let dishNames = Dishes.bundled.map(\.name)

  private static func answer(_ random: inout SeededGenerator) -> [SeenFood] {
    (0..<Int.random(in: 0...8, using: &random)).map { _ in
      let name =
        Bool.random(using: &random)
        ? heard.randomElement(using: &random)! : anyText(&random)
      return SeenFood(name: name, count: Int.random(in: .min ... .max, using: &random))
    }
  }

  private static func menuName(_ random: inout SeededGenerator) -> String {
    Bool.random(using: &random)
      ? dishNames.randomElement(using: &random)! : anyText(&random)
  }

  @Test func aFoodThatIsNoPartOfTheDishIsNeverDroppedAndTheListNeverGrows() {
    #expect(
      checkProperty(cases: 2000) { random in
        let said = Self.answer(&random)
        let menuName = Self.menuName(&random)
        let result = SeenFood.listed(said, showsFoodOrDrink: true, menuName: menuName)
        let dish = Dishes.bundled.first { $0.name == menuName }
        let isAmong = { (food: SeenFood, names: [[FoodSearch.Word]]) in
          let words = FoodMatcher.wholeWords(of: food.name).map(FoodSearch.Wanted.whole)
          return names.contains { FoodSearch.isSame(words, $0) }
        }
        var others = said.filter { !isAmong($0, dish?.parts ?? []) }
        var kept = result
        // A kind's bare word moves to the first of its parts' places, so it is looked for anywhere.
        if let dish, dish.kind != nil,
          let place = others.firstIndex(where: { isAmong($0, dish.names) })
        {
          let bare = others.remove(at: place)
          guard
            let moved = kept.firstIndex(where: { $0.name == bare.name && $0.count == bare.count })
          else { return false }
          kept.remove(at: moved)
        }
        // In their order, among what is left. A dish eaten by the piece that was listed by its
        // name may have the pieces' larger count.
        var left = kept[...]
        let isKept = others.allSatisfy { food in
          let isTheDish = dish?.isSummed == true && food.name == menuName
          // A kind's bare word also takes in the list, to give way to it where no dish is chosen.
          let isSame = { (kept: SeenFood) in
            kept.name == food.name && kept.count == food.count
              || isTheDish && kept.name == food.name
                && kept.count >= Rules.seenCounts.holding(food.count)
          }
          guard let place = left.firstIndex(where: isSame) else { return false }
          left = left[(place + 1)...]
          return true
        }
        return isKept && result.count <= said.count
      })
  }

  @Test func aNameThatIsNotADishChangesNothing() {
    #expect(
      checkProperty(cases: 2000) { random in
        let said = Self.answer(&random)
        let menuName = ["omelette", "burger", "soup", anyText(&random)]
          .randomElement(using: &random)!
        return SeenFood.listed(said, showsFoodOrDrink: true, menuName: menuName) == said
      })
  }
}
