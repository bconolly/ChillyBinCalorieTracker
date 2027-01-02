import Foundation
import TestSupport
import Testing

@testable import Tracking

private func seen(_ answer: [(String, Int)]) -> [SeenFoods.Food] {
  SeenFoods(answer.map { SeenFood(name: $0.0, count: $0.1) }).foods
}

private func kept(_ answer: [(String, Int)]) -> [String] {
  seen(answer).map { "\($0.name) \($0.count)" }
}

private let marked = "a" + String(repeating: "\u{301}", count: 4)

/// Names that lose a word to a limit: to the characters, to the scalars of one character, to the
/// scalars of them all, and to the length read at all.
private let lossyNames: [String] = [
  "rice" + String(repeating: " ", count: 200) + "pudding",
  "rice " + String(repeating: "\u{301}", count: 700) + " pudding",
  "rice " + String(repeating: marked, count: 33),
  "rice" + String(repeating: " ", count: 2000) + "pudding",
]

struct SeenFoodsTests {
  @Test func keepsAnOrdinaryAnswerInOrder() {
    #expect(kept([("Chicken", 2), ("white rice", 1)]) == ["Chicken 2", "white rice 1"])
  }

  @Test func dropsAFoodWithNoUsableName() {
    #expect(kept([("", 1), ("  \n", 1), ("\u{202E}", 1), ("Egg", 2)]) == ["Egg 2"])
  }

  @Test func makesANamePlainText() {
    #expect(kept([(" fried\negg\u{202E} ", 2)]) == ["fried egg 2"])
  }

  @Test func cutsALongNameAndSaysSo() {
    let foods = seen([(String(repeating: "a", count: 41), 5), ("Egg", 5)])
    #expect(foods.map(\.name) == [String(repeating: "a", count: 40), "Egg"])
    #expect(foods.map(\.isCut) == [true, false])
  }

  @Test(arguments: lossyNames)
  func saysWhenWordsWereLostHoweverTheyWereLost(name: String) {
    #expect(seen([(name, 5)]).map(\.isCut) == [true])
  }

  @Test func neverAddsACutNameToAnother() {
    let cut = "rice" + String(repeating: " ", count: 60) + "pudding"
    let foods = seen([("rice", 2), (cut, 5), (cut, 3), ("Rice", 4)])
    #expect(foods.map(\.name) == ["rice", "rice", "rice"])
    #expect(foods.map(\.count) == [4, 5, 3])
    #expect(foods.map(\.isCut) == [false, true, true])
  }

  @Test func readsOnlySoMuchOfAnAnswer() {
    let repeated = Array(repeating: ("egg", 1), count: 100)
    // Only the first 32 are read, so the larger count after them is not seen.
    #expect(seen(repeated + [("egg", 9)]).map(\.count) == [1])
    #expect(seen(Array(repeated.prefix(31)) + [("egg", 9)]).map(\.count) == [9])
    #expect(seen([(String(repeating: " ", count: 1000) + "egg", 1)]).isEmpty)
  }

  @Test(arguments: [
    (Int.min, 1), (-5, 1), (0, 1), (1, 1), (20, 20), (21, 20), (.max, 20),
  ])
  func cutsCountsToTheRange(given: Int, held: Int) {
    #expect(seen([("Egg", given)]).map(\.count) == [held])
  }

  /// The model lists again what it has already counted, so the counts are not added.
  @Test func keepsTheLargerCountOfAFoodNamedTwice() {
    #expect(kept([("Rice", 3), ("Egg", 2), (" rice", 2)]) == ["Rice 3", "Egg 2"])
    #expect(kept([("Rice", 1), ("rice", 2)]) == ["Rice 2"])
    #expect(kept([("Rice", .max), ("rice", .max)]) == ["Rice 20"])
  }

  @Test func keepsTheFirstEightAndStillCountsThemAgain() {
    let answer = (1...20).map { ("food \($0)", 1) } + [("food 1", 3)]
    let foods = seen(answer)
    #expect(foods.map(\.name) == (1...8).map { "food \($0)" })
    #expect(foods[0].count == 3)
  }

  /// A model that sees no food may still list some.
  @Test func dropsTheListWhereNoFoodIsShown() {
    let bread = [SeenFood(name: "bread", count: 1)]
    #expect(SeenFood.listed(bread, showsFoodOrDrink: false).isEmpty)
    #expect(SeenFood.listed(bread, showsFoodOrDrink: true) == bread)
  }

  @Test func anyAnswerIsCutToTheLimits() throws {
    let holds = checkProperty { random in
      var answer: [SeenFood] = []
      for _ in 0..<Int.random(in: 0...40, using: &random) {
        let name =
          Bool.random(using: &random)
          ? anyText(&random) : ["Egg", "egg ", "Rice", ""].randomElement(using: &random)!
        let counts = [Int.min, -1, 0, 1, 20, 21, .max, Int.random(in: -9...90, using: &random)]
        answer.append(SeenFood(name: name, count: counts.randomElement(using: &random)!))
      }
      let foods = SeenFoods(answer).foods
      let whole = foods.filter { !$0.isCut }.map { $0.name.lowercased() }
      return foods.count <= Rules.mostFoodsSeen && Set(whole).count == whole.count
        && foods.allSatisfy { food in
          (1...20).contains(food.count) && food.name.count <= 40
            && (try? Meal.checked(food.name, longest: 40)) == food.name
        }
    }
    #expect(holds)
  }
}

struct ScriptedFoodRecogniserTests {
  @Test func takesEachAnswerInTurnAndThenCannotReadThePicture() async throws {
    let recogniser: any FoodRecogniser = ScriptedFoodRecogniser([
      [SeenFood(name: "Egg", count: 1)]
    ])
    #expect(try await recogniser.foods(in: Data([1])) == [SeenFood(name: "Egg", count: 1)])
    await #expect(throws: UnreadablePicture()) { try await recogniser.foods(in: Data([2])) }
  }
}
