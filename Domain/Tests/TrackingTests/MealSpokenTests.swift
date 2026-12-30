import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func food(_ name: String, calories: Int) throws -> MealFood {
  try MealFood(name: name, energy: #require(Energy(calories: calories)))
}

struct MealSpokenTests {
  @Test func aMealOfOneFoodIsItsTypeFoodAndEnergy() throws {
    let meal = try Meal(type: .lunch, foods: [food("Ham sandwich", calories: 350)], clock: noon)
    #expect(meal.spoken(in: .calories) == "Lunch, Ham sandwich, 350 calories")
    #expect(meal.spokenAgain(in: .calories) == "Ham sandwich, 350 calories")
  }

  @Test func eachOfSeveralFoodsHasItsEnergyAndTheTotalIsSaidAsOne() throws {
    let meal = try Meal(
      type: .breakfast,
      foods: [food("Toast and Jam", calories: 160), food("Banana, raw", calories: 110)],
      clock: noon)
    #expect(
      meal.spoken(in: .calories)
        == "Breakfast, Toast and Jam, 160 calories, Banana, raw, 110 calories, total 270 calories")
    #expect(meal.spokenAgain(in: .calories) == "Toast and Jam, Banana, raw, 270 calories")
  }

  @Test func saysTheTypeThenEveryFoodInOrderThenTheEnergy() throws {
    let holds = try checkProperty { random in
      let foods = try (0..<Int.random(in: Rules.foodsInAMeal, using: &random)).map { index in
        try food("Food \(index)", calories: .random(in: 0...600, using: &random))
      }
      let type = MealType.allCases.randomElement(using: &random)!
      let unit = EnergyUnit.allCases.randomElement(using: &random)!
      let meal = try Meal(type: type, foods: foods, clock: noon)
      for said in [meal.spoken(in: unit), meal.spokenAgain(in: unit)] {
        var rest = Substring(said)
        for food in foods {
          guard let found = rest.range(of: "\(food.name), ") else { return false }
          rest = rest[found.upperBound...]
        }
        guard said.hasSuffix(meal.energy.spoken(in: unit)) else { return false }
      }
      return meal.spoken(in: unit).hasPrefix("\(type.name), ")
    }
    #expect(holds)
  }
}
