import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods
private let matcher = FoodMatcher(search: FoodSearch(foods: table))

private func offered(_ name: String) -> [String]? {
  matcher.matched(SeenFoods([SeenFood(name: name, count: 1)])).first.flatMap(FoodKinds.choices)
}

/// Words of amount and filler, and how a food was cut, none of which says which food it is.
private let before = [
  "a", "an", "the", "some", "fresh", "half a", "one", "two", "3", "12", "a slice of",
  "two pieces of", "a bowl of", "a cup of", "a plate of", "a serving of", "a portion of",
  "a handful of", "sliced", "chopped", "diced",
]
private let after = ["slice", "slices", "piece", "pieces", "wedge", "serve", "portion"]

private func surrounded(_ name: String, _ random: inout SeededGenerator) -> String {
  func some(_ words: [String], _ random: inout SeededGenerator) -> [String] {
    (0..<Int.random(in: 0...2, using: &random)).map { _ in words.randomElement(using: &random)! }
  }
  return (some(before, &random) + [name] + some(after, &random)).joined(separator: " ")
}

struct FoodKindsTests {
  @Test(arguments: [
    ("pie", "meat pie"), ("a slice of cake", "carrot cake"),
    ("two pieces of chicken", "chicken breast"), ("pasta", "carbonara"), ("pies", "quiche"),
    ("mushroom soup", "minestrone"), ("layer cake", "sponge cake"),
    ("chocolate cupcake", "chocolate muffin"), ("yellow soup", "pumpkin soup"),
    ("noodles", "ramen"), ("cooked pasta", "plain pasta"), ("sliced wrap", "kebab"),
    ("purple curry", "dhal"), ("a sandwich", "jam sandwich"), ("beige salad", "greek salad"),
    // Both are the food of "chicken" alone, so neither says which chicken it is.
    ("grilled chicken", "chicken thigh"), ("cooked chicken", "roast chicken"),
    // "Barbecued" is the same mild cooking as "bbq", which is how the list spells it.
    ("barbecued noodles", "ramen"),
  ])
  func aVagueNameIsOfferedTheFoodsOfItsKind(name: String, choice: String) throws {
    #expect(try #require(offered(name)).contains(choice))
  }

  @Test(arguments: [
    "meat pie", "apple pie", "danish pastry", "chicken breast", "pizza slice", "pancake",
    "pumpkin soup", "chicken and rice", "cheesecake", "rice", "unicorn", "roast chicken",
    "a piece of roasted chicken", "fried chicken", "plain pasta", "",
    // The table has one lemon pie, so the matcher finds it.
    "lemon pie",
    // The same food as "roast chicken", which is not what "chicken" alone is taken to be.
    "bbq chicken", "barbecued chicken", "shepherd's pie", "shepherds pie", "cottage pie",
  ])
  func aNameThatSaysWhichFoodItIsIsNotAskedAbout(name: String) {
    #expect(offered(name) == nil)
  }

  /// None of its kind's foods is right, so it is for the person to choose one.
  @Test(arguments: [
    "fish cake", "two fish cakes", "a crab cake", "salmon cake", "sliced potato cake",
    "thai fish cakes", "ice cream sandwich",
  ])
  func aFoodThatNoChoiceIsRightForIsNeverAskedAbout(name: String) {
    let matched = matcher.matched(SeenFoods([SeenFood(name: name, count: 1)]))
    #expect(matched.map(\.food) == [nil])
    #expect(offered(name) == nil)
  }

  @Test func aNameThatWasCutIsNotAskedAbout() {
    let name = "pie" + String(repeating: " ", count: 40) + "pudding"
    #expect(SeenFoods([SeenFood(name: name, count: 1)]).foods.map(\.name) == ["pie"])
    #expect(offered(name) == nil)
    #expect(offered("pie") != nil)
  }

  @Test func theChoicesAreInTheOrderOfTheFile() {
    #expect(
      offered("wrap") == ["burrito", "chicken wrap", "falafel wrap", "kebab", "salad wrap"])
  }

  @Test func everyKindIsReadWithAtLeastFourChoicesInOrderAndNoWordTwice() {
    let lines = FoodKinds.text.split(separator: "\n").filter { !$0.hasPrefix("#") }
    // One line names what is never asked about.
    #expect(FoodKinds.bundled.count == lines.count - 1)
    #expect(!FoodKinds.neverAsked.isEmpty)
    #expect(FoodKinds.bundled.count == 8)
    let words = FoodKinds.bundled.flatMap(\.words)
    #expect(Set(words).count == words.count)
    for kind in FoodKinds.bundled {
      #expect(kind.choices.count >= 4)
      #expect(kind.choices == kind.choices.sorted())
      #expect(Set(kind.choices).count == kind.choices.count)
    }
  }

  @Test func everyChoiceIsAnEverydayNameWhoseFoodIsInTheTable() throws {
    for choice in FoodKinds.bundled.flatMap(\.choices) {
      let listed = try #require(EverydayFoods.bundled.first { $0.name == choice }, "\(choice)")
      let chosen = try #require(matcher.chosen(choice), "\(choice)")
      #expect(chosen.food.id == listed.id && chosen.food.name == listed.foodName)
      #expect(chosen.serve == listed.firstServe(of: chosen.food))
    }
  }

  @Test func aChoiceWhoseFoodTheTableHasLostGivesNone() throws {
    let cheesecake = try #require(matcher.chosen("cheesecake")).food
    let others = table.filter { $0.id != cheesecake.id }
    let renamed = Food(
      id: cheesecake.id, name: "Something else", energyPer100g: cheesecake.energyPer100g,
      serves: cheesecake.serves)
    for foods in [others, others + [renamed]] {
      #expect(FoodMatcher(search: FoodSearch(foods: foods)).chosen("cheesecake") == nil)
    }
    #expect(matcher.chosen("unicorn") == nil)
  }

  /// So many words that the name is cut leave it with no list, as for any cut name.
  @Test func amountsAndFillerAroundAVagueNameNeverChangeItsList() {
    let vague =
      FoodKinds.bundled.flatMap(\.words).map { String(decoding: $0, as: UTF8.self) }
      + ["pies", "cakes", "noodles", "mushroom soup", "layer cake", "yellow soup"]
    #expect(
      checkProperty { random in
        let name = vague.randomElement(using: &random)!
        let said = surrounded(name, &random)
        let isCut = SeenFoods([SeenFood(name: said, count: 1)]).foods[0].isCut
        return offered(name) != nil && offered(said) == (isCut ? nil : offered(name))
      })
  }

  @Test func aNameThatSaysWhichFoodItIsNeverGetsAList() {
    let named =
      FoodKinds.bundled.flatMap(\.choices)
      + ["meat pie", "apple pie", "danish pastry", "chicken breast", "pizza", "pancake"]
    #expect(
      checkProperty(cases: 2000) { random in
        offered(surrounded(named.randomElement(using: &random)!, &random)) == nil
      })
  }
}
