import Foundation
import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods

private func food(_ name: String) -> Food {
  Food(
    id: name, name: name, energyPer100g: .zero,
    serves: [FoodServe(label: "1 piece", tenthsOfAGram: 1000)])
}

private let matcher = FoodMatcher(search: FoodSearch(foods: table))

private func match(_ name: String, in names: [String]) -> String? {
  FoodMatcher(search: FoodSearch(foods: names.map(food))).match(name)?.name
}

/// Names as a photo model would say them, with what the bundled table gives each.
private let everyday: [(String, String?)] = [
  ("white rice", "Rice, white, cooked"), ("steamed white rice", "Rice, white, cooked"),
  ("brown rice", "Rice, brown, cooked"), ("rice", "Rice, white, cooked"),
  ("fried rice", "Fried rice"),
  (
    "grilled chicken breast",
    "Chicken, breast, lean, baked, roasted, fried, grilled or BBQ'd, no added fat"
  ),
  ("chicken", "Chicken, barbecued, with skin"), ("roast chicken", "Chicken, barbecued, with skin"),
  ("steamed broccoli", "Broccoli, fresh, boiled, microwaved or steamed, drained"),
  ("broccoli", "Broccoli, fresh, boiled, microwaved or steamed, drained"),
  ("fried egg", "Egg, chicken, whole, fried, no fat added"),
  ("a fried egg", "Egg, chicken, whole, fried, no fat added"),
  ("boiled egg", "Egg, chicken, whole, hard-boiled"),
  ("scrambled eggs", "Egg, chicken, scrambled, with cow's milk, no fat added"),
  ("apple", "Apple, green skin, unpeeled, raw"), ("banana", "Banana, cavendish, peeled, raw"),
  ("orange", "Orange, peeled, raw"), ("strawberries", "Strawberry, raw"),
  ("pasta", "Pasta, white, plain, boiled, no added salt"),
  ("satay sauce", "Sauce, satay"), ("soy sauce", "Sauce, soy"),
  (
    "caesar salad",
    "Salad, caesar, made with lettuce, bacon, parmesan, croutons & egg, no added dressing"
  ),
  ("dressing", "Dressing, creamy, regular fat"), ("lettuce", "Lettuce, cos, raw"),
  ("tomato", "Tomato, cherry or grape, raw"), ("sliced cucumber", "Cucumber, raw"),
  ("carrots", "Carrot, raw"), ("peas", "Pea, green, cooked, no added fat"),
  ("green beans", "Bean, green, baked, roasted, fried, stir-fried, grilled or BBQ'd, added fat"),
  ("baked beans", "Baked beans, canned in tomato sauce"),
  (
    "potato",
    "Potato, unpeeled, baked, roasted, fried, stir-fried, grilled or BBQ'd, no added fat"
  ),
  ("hash brown", "Potato, hash brown, purchased frozen, cooked"),
  ("avocado", "Avocado, raw"), ("white bread", "Bread, white"), ("butter", "Butter"),
  ("peanut butter", "Peanut butter, added sugar & salt"),
  ("bacon", "Bacon, middle rasher, lean, cooked"), ("sausage", "Sausage, beef, cooked"),
  ("steak", "Beef, steak, lean, baked, roasted, fried, grilled or BBQ'd, no added fat"),
  ("grilled salmon", "Salmon, baked, roasted, fried, grilled or BBQ'd, no added fat"),
  ("tofu", "Tofu (soy bean curd), firm, as purchased"), ("feta", "Cheese, fetta (feta)"),
  ("cheddar cheese", "Cheese, cheddar, natural, plain"),
  ("greek yogurt", "Yoghurt, natural, greek style (~10% fat)"),
  ("porridge", "Porridge, rolled oats, made with water"),
  ("noodles", "Noodle, wheat, Asian style, cooked"),
  ("ham sandwich", "Sandwich or roll, ham"), ("hummus", "Dip, hummus (hommus)"),
  ("orange juice", "Juice, orange"), ("coffee", "Coffee"),
  (
    "sweet potato",
    "Sweet potato, orange flesh, peeled, baked, roasted, fried, stir-fried, grilled or BBQ'd, no added fat"
  ),
  ("mashed potato", "Potato, mashed, with cow's milk & butter or dairy blend"),
  ("almonds", "Nut, almond, raw/natural, unsalted"), ("cola", "Soft drink, cola flavour"),
  ("tuna", "Tuna, cooked"), ("tomato sauce", "Sauce, tomato, regular"),
  ("beef", "Beef, roast, lean, baked or roasted, added fat"), ("salad dressing", nil),
  ("dumplings", nil), ("sushi", nil), ("chicken sushi", "Sushi, chicken"),
  ("coleslaw", "Salad, coleslaw, added dressing"),
  ("sauce", nil), ("salad", nil), ("green salad", nil), ("chips", nil), ("hot chips", nil),
  ("french fries", nil), ("meat", nil), ("vegetables", nil), ("soup", nil), ("curry", nil),
  ("pizza", nil), ("muffin", nil), ("oatmeal", nil), ("white toast", nil), ("spaghetti", nil),
  ("spaghetti bolognese", nil), ("buttered toast", nil), ("cookie", nil), ("unicorn", nil),
]

struct FoodMatcherTests {
  @Test(arguments: everyday)
  func matchesEverydayNames(seen: String, expected: String?) {
    #expect(matcher.match(seen)?.name == expected)
  }

  @Test func aFirstPartOfTwoWordsIsOneThing() {
    #expect(match("rice", in: ["Rice bran, cooked"]) == nil)
    #expect(match("potato", in: ["Sweet potato, baked"]) == nil)
    #expect(match("rice bran", in: ["Rice bran, cooked"]) == "Rice bran, cooked")
    #expect(match("sandwich", in: ["Sandwich or roll, ham"]) == nil)
    #expect(match("ham roll", in: ["Sandwich or roll, ham"]) == "Sandwich or roll, ham")
  }

  @Test func onlySomeKindsCanGoUnsaid() {
    #expect(match("steak", in: ["Pie, steak & kidney", "Sandwich, steak"]) == nil)
    #expect(match("steak", in: ["Sandwich, steak", "Beef, steak"]) == "Beef, steak")
  }

  @Test func leavesOutAnOffCutOrDeliMeatUnlessItIsSaid() {
    let names = ["Chicken, skin, baked", "Chicken, separable fat", "Chicken, roast, deli-sliced"]
    #expect(match("chicken", in: names) == nil)
    #expect(match("chicken skin", in: names) == names[0])
    #expect(match("deli chicken", in: names) == names[2])
  }

  @Test func picksWhatIsEatenOverRawOrDry() {
    #expect(match("rice", in: ["Rice, uncooked", "Rice, cooked"]) == "Rice, cooked")
    #expect(match("egg", in: ["Egg, raw", "Egg, boiled"]) == "Egg, boiled")
    #expect(match("apple", in: ["Apple, raw", "Apple, baked"]) == "Apple, raw")
    #expect(match("raw egg", in: ["Egg, raw", "Egg, boiled"]) == "Egg, raw")
  }

  @Test func matchesNoNameThatWasCut() {
    let name = "rice" + String(repeating: " ", count: 40) + "pudding"
    let seen = SeenFoods([SeenFood(name: name, grams: 1)])
    #expect(seen.foods.map(\.name) == ["rice"])
    #expect(matcher.match("rice") != nil)
    #expect(matcher.matched(seen).map(\.food) == [nil])
  }

  @Test func matchesEachFoodSeenInOrder() {
    let seen = SeenFoods(["apple", "unicorn"].map { SeenFood(name: $0, grams: 100) })
    let matched = matcher.matched(seen)
    #expect(matched.map(\.seen) == seen.foods)
    #expect(matched.map(\.food?.name) == ["Apple, green skin, unpeeled, raw", nil])
  }

  @Test @MainActor func theLibraryMatchesWhatWasSeen() async {
    let seen = SeenFoods([SeenFood(name: "apple", grams: 100)])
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
