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
      return foods.count <= 12 && Set(foods.map { $0.name.lowercased() }).count == foods.count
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
