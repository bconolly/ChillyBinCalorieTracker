import Foundation
import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods
private let noon = FixedClock(
  now: instant("2026-12-30T01:00:00Z"), timeZone: zone("Australia/Sydney"))
private let slice = FoodServe(label: "1 slice", tenthsOfAGram: 270)

private func food(kilojoules: Int = 1241) -> Food {
  Food(
    id: "F1", name: "Bread, white, toasted", energyPer100g: Energy(kilojoules: kilojoules)!,
    serves: [slice])
}

struct ServeTests {
  @Test func aNumberOfServesGivesWeightEnergyAndTheMealToSave() throws {
    let portion = try Portion(of: food(), .serves(slice, count: 2))
    #expect(portion.tenthsOfAGram == 540)
    // 670.14 kJ
    #expect(portion.energy.kilojoules == 670)
    let food = try portion.mealFood()
    let meal = try built([food], clock: noon)
    #expect(meal.foods == [food])
    #expect(meal.name == "Bread, white, toasted")
    #expect(meal.energy == portion.energy)
  }

  @Test(arguments: [(499, 0), (500, 1), (1499, 1), (1500, 2)])
  func roundsHalvesUp(kilojoules: Int, expected: Int) throws {
    let tenth = FoodServe(label: "a bit", tenthsOfAGram: 1)
    let item = Food(
      id: "F1", name: "Jam", energyPer100g: Energy(kilojoules: kilojoules)!, serves: [tenth])
    #expect(try Portion(of: item, .serves(tenth, count: 1)).energy.kilojoules == expected)
  }

  @Test func roundsOnceForAllTheServes() throws {
    // 335.34 kJ a slice, so rounding each would give 1,005.
    let portion = try Portion(of: food(kilojoules: 1242), .serves(slice, count: 3))
    #expect(portion.energy.kilojoules == 1006)
  }

  @Test(arguments: [0, -1, 100, Int.max, Int.min])
  func refusesANumberOfServesOutOfRange(count: Int) {
    #expect(throws: Portion.Refusal.serveCount) {
      try Portion(of: food(), .serves(slice, count: count))
    }
  }

  @Test(arguments: [0, -1, 10_001, Int.max, Int.min])
  func refusesGramsOutOfRange(grams: Int) {
    #expect(throws: Portion.Refusal.grams) { try Portion(of: food(), .grams(grams)) }
  }

  @Test func refusesAServeTheFoodDoesNotHave() {
    let other = FoodServe(label: "1 loaf", tenthsOfAGram: 7000)
    #expect(throws: Portion.Refusal.notItsServe) {
      try Portion(of: food(), .serves(other, count: 1))
    }
  }

  @Test func refusesMoreEnergyThanAMealCanHave() throws {
    let fat = food(kilojoules: 3700)
    #expect(try Portion(of: fat, .grams(2261)).energy <= .mostPerMeal)
    #expect(throws: Portion.Refusal.tooMuchEnergy) { try Portion(of: fat, .grams(2262)) }
  }

  @Test func knowsWhatFitsAMeal() throws {
    #expect(Energy.zero.fitsAMeal)
    #expect(Energy.mostPerMeal.fitsAMeal)
    #expect(try !#require(Energy(kilojoules: Energy.mostPerMeal.kilojoules + 1)).fitsAMeal)
  }

  @Test func aPortionWithNoEnergyCanBeSaved() throws {
    let water = try #require(table.first { $0.name == "Water, tap" })
    let portion = try Portion(of: water, .serves(water.usualServe, count: 1))
    #expect(try built([portion.mealFood()], clock: noon).energy == .zero)
  }

  @Test(arguments: [
    ("1", 1), (" 250 ", 250), ("1,000", 1000), ("10 000", 10_000), ("10000", 10_000),
  ])
  func readsTypedGrams(text: String, grams: Int) {
    #expect(Portion.grams(typed: text) == grams)
  }

  @Test(arguments: ["", " ", "0", "-1", "1.5", "1,5", "10001", "99999999999999999999", "5g", "١"])
  func refusesGramsThatCouldMeanSomethingElse(text: String) {
    #expect(Portion.grams(typed: text) == nil)
  }
}

struct ServePropertyTests {
  /// Nothing for a portion with more energy than a meal can have, which counts as the most.
  private func kilojoules(_ item: Food, _ amount: Portion.Amount) throws -> Int {
    do { return try Portion(of: item, amount).energy.kilojoules } catch Portion.Refusal
      .tooMuchEnergy
    { return .max }
  }

  @Test func moreServesOrGramsNeverMeansLessEnergy() throws {
    #expect(
      try checkProperty { random in
        let item = table.randomElement(using: &random)!
        let serve = item.serves.randomElement(using: &random)!
        let counts = [Rules.serveCounts, Rules.serveCounts]
          .map { Int.random(in: $0, using: &random) }.sorted()
        let grams = [Rules.grams, Rules.grams].map { Int.random(in: $0, using: &random) }.sorted()
        return try kilojoules(item, .serves(serve, count: counts[0]))
          <= kilojoules(item, .serves(serve, count: counts[1]))
          && kilojoules(item, .grams(grams[0])) <= kilojoules(item, .grams(grams[1]))
      })
  }

  @Test func readsBackAnyGramsItAllows() {
    #expect(
      checkProperty { random in
        let grams = Int.random(in: Rules.grams, using: &random)
        return Portion.grams(typed: String(grams)) == grams
      })
  }

  @Test func noTypedGramsCrashIt() {
    #expect(
      checkProperty { random in
        Portion.grams(typed: anyText(&random)).map(Rules.grams.contains) ?? true
      })
  }
}
