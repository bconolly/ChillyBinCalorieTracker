import Foundation
import TestSupport
import Testing

@testable import Tracking

private func seen(_ answer: [(String, Int)]) -> [SeenFoods.Food] {
  SeenFoods(answer.map { SeenFood(name: $0.0, grams: $0.1) }).foods
}

private func kept(_ answer: [(String, Int)]) -> [String] {
  seen(answer).map { "\($0.name) \($0.grams)" }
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
    #expect(kept([("Chicken", 150), ("white rice", 190)]) == ["Chicken 150", "white rice 190"])
  }

  @Test func dropsAFoodWithNoUsableName() {
    #expect(kept([("", 1), ("  \n", 1), ("\u{202E}", 1), ("Egg", 50)]) == ["Egg 50"])
  }

  @Test func makesANamePlainText() {
    #expect(kept([(" fried\negg\u{202E} ", 50)]) == ["fried egg 50"])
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
    let foods = seen([("rice", 100), (cut, 50), (cut, 20), ("Rice", 1)])
    #expect(foods.map(\.name) == ["rice", "rice", "rice"])
    #expect(foods.map(\.grams) == [101, 50, 20])
    #expect(foods.map(\.isCut) == [false, true, true])
  }

  @Test func readsOnlySoMuchOfAnAnswer() {
    let repeated = Array(repeating: ("egg", 1), count: 100)
    #expect(seen(repeated).map(\.grams) == [48])
    #expect(seen([(String(repeating: " ", count: 1000) + "egg", 1)]).isEmpty)
  }

  @Test(arguments: [
    (Int.min, 1), (-5, 1), (0, 1), (1, 1), (2000, 2000), (2001, 2000), (.max, 2000),
  ])
  func cutsGramsToTheRange(given: Int, held: Int) {
    #expect(seen([("Egg", given)]).map(\.grams) == [held])
  }

  @Test func addsUpAFoodNamedTwiceWithinTheLimit() {
    #expect(kept([("Rice", 100), ("Egg", 50), (" rice", 80)]) == ["Rice 180", "Egg 50"])
    #expect(kept([("Rice", .max), ("rice", .max)]) == ["Rice 2000"])
  }

  @Test func keepsTheFirstTwelveAndStillAddsToThem() {
    let answer = (1...20).map { ("food \($0)", 10) } + [("food 1", 10)]
    let foods = seen(answer)
    #expect(foods.map(\.name) == (1...12).map { "food \($0)" })
    #expect(foods[0].grams == 20)
  }

  @Test func anyAnswerIsCutToTheLimits() throws {
    let holds = checkProperty { random in
      var answer: [SeenFood] = []
      for _ in 0..<Int.random(in: 0...40, using: &random) {
        let name =
          Bool.random(using: &random)
          ? anyText(&random) : ["Egg", "egg ", "Rice", ""].randomElement(using: &random)!
        let grams = [
          Int.min, -1, 0, 1, 2000, 2001, .max, Int.random(in: -9...9000, using: &random),
        ]
        answer.append(SeenFood(name: name, grams: grams.randomElement(using: &random)!))
      }
      let foods = SeenFoods(answer).foods
      let whole = foods.filter { !$0.isCut }.map { $0.name.lowercased() }
      return foods.count <= 12 && Set(whole).count == whole.count
        && foods.allSatisfy { food in
          (1...2000).contains(food.grams) && food.name.count <= 40
            && (try? Meal.checked(food.name, longest: 40)) == food.name
        }
    }
    #expect(holds)
  }
}

struct ScriptedFoodRecogniserTests {
  @Test func takesEachAnswerInTurnAndThenCannotReadThePicture() async throws {
    let recogniser: any FoodRecogniser = ScriptedFoodRecogniser([
      [SeenFood(name: "Egg", grams: 50)]
    ])
    #expect(try await recogniser.foods(in: Data([1])) == [SeenFood(name: "Egg", grams: 50)])
    await #expect(throws: UnreadablePicture()) { try await recogniser.foods(in: Data([2])) }
  }
}
