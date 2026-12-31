import Foundation
import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods

private func food(_ name: String, _ energy: Int = 500) -> Food {
  Food(
    id: name, name: name, energyPer100g: kilojoules(energy),
    serves: [FoodServe(label: "1 piece", tenthsOfAGram: 1000)])
}

private let matcher = FoodMatcher(search: FoodSearch(foods: table))

/// The match from the strict rules alone, as the small tables hold nothing of the list.
private func match(_ name: String, in foods: [Food]) -> String? {
  FoodMatcher(search: FoodSearch(foods: foods)).match(name)?.name
}

private func match(_ name: String, in names: [String]) -> String? {
  match(name, in: names.map { food($0) })
}

struct FoodMatcherTests {
  @Test func theFirstPartHasToBeSaidInFull() {
    #expect(match("rice", in: ["Rice bran, cooked"]) == nil)
    #expect(match("potato", in: ["Sweet potato, baked"]) == nil)
    #expect(match("rice bran", in: ["Rice bran, cooked"]) == "Rice bran, cooked")
    #expect(match("steak", in: ["Pie, steak", "Beef, steak"]) == nil)
    #expect(match("bran", in: ["Rice bran, cooked"]) == nil)
  }

  @Test func theLastWordSaidIsPartOfWhatTheFoodIs() {
    #expect(match("chicken salt", in: ["Chicken, added salt"]) == nil)
    #expect(match("chicken salt", in: ["Salt, chicken"]) == "Salt, chicken")
  }

  @Test(arguments: ["Rice, cooked with milk", "Rice, no milk", "Rice, without milk"])
  func aWordIsNotSaidOfWhatAFoodIsMadeWithOrWithout(name: String) {
    #expect(match("milk rice", in: [name]) == nil)
  }

  @Test(arguments: [
    "uncooked", "dry", "dried", "dehydrated", "dry powder", "concentrate", "concentrated",
    "condensed", "base", "powder",
  ])
  func neverAFormThatIsNotEatenUnlessItIsSaid(form: String) {
    let name = "Stock, \(form)"
    #expect(match("stock", in: [name]) == nil)
    #expect(match("\(form) stock", in: [name]) == name)
  }

  @Test(arguments: [
    "bacon", "bean", "beef", "broccoli", "cauliflower", "chicken", "corn", "couscous", "egg",
    "fish", "lamb", "lentil", "meatball", "noodle", "pasta", "pork", "potato", "prawn",
    "pumpkin", "quinoa", "rice", "salmon", "sausage", "turkey", "veal", "zucchini",
  ])
  func neverRawWhatIsCookedToBeEatenUnlessItIsSaid(kind: String) {
    let name = "\(kind), raw"
    #expect(match(kind, in: [name]) == nil)
    #expect(match("raw \(kind)", in: [name]) == name)
    #expect(match("guava", in: ["Guava, raw"]) == "Guava, raw")
  }

  @Test func isNoneWhereTheLikelyFoodsDifferWidelyInEnergy() {
    let close = [food("Tart, lemon", 1000), food("Tart, jam", 1250)]
    #expect(match("tart", in: close) == "Tart, lemon")
    let apart = [food("Tart, lemon", 1000), food("Tart, jam", 1251)]
    #expect(match("tart", in: apart) == nil)
    #expect(match("jam tart", in: apart) == "Tart, jam")
  }

  @Test func countsTheEnergyOfEveryFoodThatHoldsTheWords() {
    // Only the first is named by the word alone, which does not make it the one meant.
    let foods = [food("Sandwich, steak", 700), food("Sandwich or roll, cheese", 1300)]
    #expect(match("sandwich", in: foods) == nil)
    #expect(match("sandwich", in: [foods[0]]) == "Sandwich, steak")
  }

  @Test func aFoodWhoseEveryWordIsSaidIsTheOne() {
    let foods = [food("Tart, jam", 1000), food("Tart, jam, iced", 2000)]
    #expect(match("jam tart", in: foods) == "Tart, jam")
  }

  @Test func onlyWordsOfAmountAndFillerAreLeftOut() {
    let foods = [food("Guava")]
    for said in [
      "a guava", "an guava", "the guava", "some guava", "fresh guava", "half a guava",
      "2 guavas", "one guava", "two guavas", "three guavas", "four guavas", "slice of guava",
      "guava slices", "guava wedge", "guava piece", "guava stick", "guava fillet",
      "a serve of guava", "a serving of guava", "a portion of guava", "a scoop of guava",
      "a handful of guava", "a glass of guava", "a cup of guava", "a bowl of guava",
      "a mug of guava", "a can of guava", "a bottle of guava", "a plate of guava",
      "a tablespoon of guava", "a teaspoon of guava", "a tbsp of guava", "a tsp of guava",
      "two cups of guava", "guava wedges",
    ] {
      #expect(match(said, in: foods) == "Guava", "\(said)")
    }
    for said in [
      "green guava", "fried guava", "toasted guava", "guava cup", "guava glass", "glass guava",
      "cup guava",
    ] {
      #expect(match(said, in: foods) == nil, "\(said)")
    }
    #expect(match("a cup of", in: foods) == nil)
  }

  @Test func looksInTheListBeforeLeavingAnyWordOut() {
    #expect(matcher.match("potato wedges")?.name.hasPrefix("Potato, wedges") == true)
    #expect(matcher.match("fish sticks")?.name.hasPrefix("Fish finger") == true)
    #expect(matcher.match("a slice of white bread")?.name == "Bread, white")
    #expect(matcher.match("greek yogurt")?.name == "Yoghurt, natural, greek style (~10% fat)")
  }

  @Test func aListedIdThatNamesAnotherFoodIsNotTaken() {
    // The id the list gives for rice, on another food.
    let other = Food(
      id: "F007661", name: "Guava", energyPer100g: kilojoules(100),
      serves: [FoodServe(label: "1 piece", tenthsOfAGram: 1000)])
    #expect(match("rice", in: [other]) == nil)
    #expect(match("rice", in: [other, food("Rice, white, cooked")]) == "Rice, white, cooked")
  }

  /// "Pie" alone may be sweet or savoury, so it is for the person to say which.
  @Test func aPlainPieIsNoOneFood() {
    for said in [
      "pie", "pies", "a pie", "a slice of pie", "2 pies", "half a pie", "baked pie",
      "a plate of pie",
    ] {
      #expect(matcher.match(said)?.name == nil, "\(said)")
    }
    #expect(matcher.match("meat pie")?.name == "Pie, savoury, meat")
    #expect(matcher.match("apple pie")?.name == "Pie, sweet, apple")
  }

  @Test func noAmountOrFillerAroundPieEverGivesItAFood() {
    let around = [
      "a", "an", "the", "some", "of", "fresh", "half", "one", "two", "3", "12", "slice of",
      "wedges", "piece of", "serving", "portion of", "scoop", "handful of", "plate of",
      "bowl of", "cups of",
    ]
    #expect(
      checkProperty { random in
        func some(_ random: inout SeededGenerator) -> [String] {
          (0..<Int.random(in: 0...3, using: &random)).map { _ in
            around.randomElement(using: &random)!
          }
        }
        let pie = ["pie", "pies", "Pie"].randomElement(using: &random)!
        let said = (some(&random) + [pie] + some(&random)).joined(separator: " ")
        return matcher.match(said) == nil
      })
  }

  @Test func matchesNoNameThatWasCut() {
    let name = "rice" + String(repeating: " ", count: 40) + "pudding"
    let seen = SeenFoods([SeenFood(name: name, count: 1)])
    #expect(seen.foods.map(\.name) == ["rice"])
    #expect(matcher.match("rice") != nil)
    #expect(matcher.matched(seen).map(\.food) == [nil])
  }

  @Test func matchesEachFoodSeenInOrder() {
    let seen = SeenFoods(["apple", "unicorn"].map { SeenFood(name: $0, count: 1) })
    let matched = matcher.matched(seen)
    #expect(matched.map(\.seen) == seen.foods)
    #expect(matched.map(\.food?.name) == ["Apple, red skin, unpeeled, raw", nil])
  }

  @Test @MainActor func theLibraryMatchesWhatWasSeen() async {
    let seen = SeenFoods([SeenFood(name: "apple", count: 1)])
    #expect(await FoodLibrary().matched(seen) == matcher.matched(seen))
    let broken = FoodLibrary { throw FoodTable.Failure.missing }
    #expect(await broken.matched(seen) == nil)
  }

  @Test func anyNameNeverCrashesAndAMatchIsATableFood() throws {
    let holds = checkProperty(cases: 100) { random in
      let found = matcher.match(anyText(&random))
      return found.map { food in table.contains(food) } ?? true
    }
    #expect(holds)
  }
}
