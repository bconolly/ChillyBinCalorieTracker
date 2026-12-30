import Foundation
import TestSupport
import Testing

@testable import Tracking

/// 7 am in Sydney.
private let morning = FixedClock(
  now: instant("2026-12-28T20:00:00Z"), timeZone: zone("Australia/Sydney"))

private func food(_ name: String = "Toast", amount: String = "", calories: Int = 100) throws
  -> MealFood
{
  try MealFood(name: name, amount: amount, energy: #require(Energy(calories: calories)))
}

private func meal(of foods: [MealFood], type: MealType? = nil) throws -> Meal {
  try Meal(type: type ?? .breakfast, foods: foods, clock: morning)
}

/// A meal of up to the most foods, as large as a meal may be.
private func randomFoods(_ random: inout SeededGenerator) throws -> [MealFood] {
  let count = Int.random(in: Rules.foodsInAMeal, using: &random)
  let most = Energy.mostPerMeal.kilojoules / count
  return try (0..<count).map { index in
    let energy = try #require(Energy(kilojoules: .random(in: 0...most, using: &random)))
    return try MealFood(name: "Food \(index)", energy: energy)
  }
}

struct MealFoodTests {
  @Test func keepsItsNameAmountAndEnergy() throws {
    let toast = try food(" Toast, white bread ", amount: " 2 × 1 slice, 30 g\n", calories: 160)
    #expect(toast.name == "Toast, white bread")
    #expect(toast.amount == "2 × 1 slice, 30 g")
    #expect(toast.energy.calories == 160)
    #expect(try food(amount: "  ").amount == "")
    #expect(try food(amount: String(repeating: "a", count: 200)).amount.count == 200)
  }

  @Test(arguments: [
    ("", "", MealFood.Refusal.name(.noName)), ("To\u{200B}ast", "", .name(.nameNotPlain)),
    (String(repeating: "a", count: 161), "", .name(.nameTooLong)),
    ("Toast", String(repeating: "a", count: 201), .amountTooLong),
    ("Toast", "1\nslice", .amountNotPlain), ("Toast", "\u{200D}", .amountNotPlain),
  ])
  func refusesBadWords(name: String, amount: String, refusal: MealFood.Refusal) {
    #expect(throws: refusal) { try food(name, amount: amount) }
  }

  @Test func refusesMoreEnergyThanAMealCanHave() {
    #expect(throws: MealFood.Refusal.tooMuchEnergy) { try food(calories: 20_001) }
  }

  @Test func readsBackWhatNewOnesWouldRefuse() throws {
    let long = String(repeating: "a", count: 300)
    let saved = try #require(MealFood.saved(name: long, amount: long, energy: .mostPerMeal))
    #expect((saved.name, saved.amount) == (long, long))
    let damaged = String(repeating: "a", count: 4_001)
    #expect(MealFood.saved(name: " ", amount: "", energy: .zero) == nil)
    #expect(MealFood.saved(name: damaged, amount: "", energy: .zero) == nil)
    #expect(MealFood.saved(name: "Toast", amount: damaged, energy: .zero) == nil)
    let huge = try #require(Energy(kilojoules: 1_000_001))
    #expect(MealFood.saved(name: "Toast", amount: "", energy: huge) == nil)
  }
}

struct MealOfFoodsTests {
  @Test func holdsItsFoodsAndTheirSum() throws {
    let foods = try [food(calories: 160), food("Banana, raw", calories: 110)]
    let breakfast = try meal(of: foods)
    #expect(breakfast.foods == foods)
    #expect(breakfast.energy.calories == 270)
    #expect(breakfast.type == .breakfast)
    #expect(try meal(of: foods, type: .dinner).type == .dinner)
    #expect(breakfast.day.text == "29/12/2026")
    #expect(breakfast.loggedAt == morning.now)
  }

  // Food names have commas of their own, so three or more are parted by semicolons.
  @Test(arguments: [
    (["Ham sandwich"], "Ham sandwich"),
    (["Toast, white bread", "Banana, raw"], "Toast, white bread and Banana, raw"),
    (["Toast, white bread", "Banana, raw", "Tea"], "Toast, white bread; Banana, raw and Tea"),
    (["A", "B", "C", "D"], "A; B; C and D"),
  ])
  func namesItsFoodsInOneLine(names: [String], line: String) throws {
    #expect(try meal(of: names.map { try food($0) }).name == line)
  }

  @Test func holdsFromOneToThirtyFoods() throws {
    let toast = try food(calories: 1)
    #expect(throws: Meal.FoodsRefusal.noFoods) { try meal(of: []) }
    #expect(try meal(of: Array(repeating: toast, count: 30)).foods.count == 30)
    #expect(throws: Meal.FoodsRefusal.tooManyFoods) {
      try meal(of: Array(repeating: toast, count: 31))
    }
  }

  @Test func refusesASumOverWhatAMealCanHaveOrATimeThatIsNoTime() throws {
    let half = try food(calories: 10_000)
    #expect(try meal(of: [half, half]).energy == .mostPerMeal)
    #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) { try meal(of: [half, half, food()]) }
    let noTime = FixedClock(now: Date(timeIntervalSince1970: .nan), timeZone: morning.timeZone)
    #expect(throws: Meal.FoodsRefusal.noTime) {
      try Meal(type: .lunch, foods: [half], clock: noTime)
    }
  }

  @Test func aMealOfOneNameIsOneFoodWithTheTypeGiven() throws {
    let toast = try Meal(
      name: "Toast", energy: .mostPerMeal, clock: morning, type: .breakfast)
    #expect(toast.foods == [try MealFood(name: "Toast", energy: .mostPerMeal)])
    #expect(toast.type == .breakfast)
    let lunch = try Meal(name: "Toast", energy: .zero, clock: morning, type: .lunch)
    #expect(lunch.type == .lunch)
  }

  @Test func aRowSavedWithoutATypeTakesThatOfTheTimeItWasLogged() throws {
    let at = morning.now
    let day = morning.today
    let zone = morning.timeZone
    let saved = try #require(
      Meal.savedWithoutType(
        id: UUID(), name: "Toast", energy: .zero, day: day, loggedAt: at, timeZone: zone))
    #expect(saved.type == .breakfast)
    let made = try Meal(
      id: saved.id, name: "Toast", energy: .zero, day: day, loggedAt: at, type: .breakfast)
    #expect(made == saved)
  }

  @Test func readsBackASavedMealOfFoods() throws {
    let toast = try food()
    func saved(_ foods: [MealFood], at: Date = morning.now) -> Meal? {
      Meal.saved(id: UUID(), type: .lunch, foods: foods, day: morning.today, loggedAt: at)
    }
    #expect(saved(Array(repeating: toast, count: 31))?.foods.count == 31)
    #expect(saved([toast])?.type == .lunch)
    #expect(saved([]) == nil)
    #expect(saved(Array(repeating: toast, count: 1_001)) == nil)
    let most = try #require(MealFood.saved(name: "A", amount: "", energy: kilojoules(1_000_000)))
    #expect(saved([most])?.energy.kilojoules == 1_000_000)
    #expect(saved([most, toast]) == nil)
    #expect(saved([toast], at: Date(timeIntervalSince1970: .infinity)) == nil)
  }

  @Test func changingAMealKeepsItsType() throws {
    let old = try meal(of: [food()], type: .dinner)
    var builder = MealBuilder(changing: old)
    try retype(&builder) { $0.name = "Jam" }
    #expect(try builder.meal(clock: morning).type == .dinner)
  }

  @Test func aMealsEnergyIsAlwaysTheSumOfItsFoods() throws {
    #expect(
      try checkProperty { random in
        let foods = try randomFoods(&random)
        let made = try meal(of: foods)
        let read = try #require(
          Meal.saved(
            id: made.id, type: made.type, foods: made.foods, day: made.day,
            loggedAt: made.loggedAt))
        let sum = foods.map(\.energy.kilojoules).reduce(0, +)
        return made.energy.kilojoules == sum && read == made
      })
  }
}
