import Foundation
import TestSupport
import Testing

@testable import Tracking

/// 7 am in Sydney.
private let morning = FixedClock(
  now: instant("2026-12-28T20:00:00Z"), timeZone: zone("Australia/Sydney"))

private func food(_ name: String = "Toast", calories: Int = 100) throws -> MealFood {
  try MealFood(name: name, energy: #require(Energy(calories: calories)))
}

private func started(_ foods: [MealFood] = [], logged: Set<MealType> = []) throws -> MealBuilder {
  var builder = MealBuilder(clock: morning, logged: logged)
  try builder.add(foods)
  return builder
}

/// A saved meal of 1 to 30 foods, some past the limits for entering one.
private func savedMeal(_ random: inout SeededGenerator) -> Meal {
  let names = ["Toast", " Jam ", "two\nlines", String(repeating: "a", count: 300)]
  let foods = (0..<Int.random(in: Rules.foodsInAMeal, using: &random)).map { _ in
    MealFood.saved(
      name: names.randomElement(using: &random)!,
      amount: ["", "150 g"].randomElement(using: &random)!,
      energy: Energy(kilojoules: .random(in: 0...30_000, using: &random))!)!
  }
  return Meal.saved(
    id: UUID(), type: MealType.allCases.randomElement(using: &random)!, foods: foods,
    day: morning.today, loggedAt: morning.now - Double(Int.random(in: 0...999, using: &random)))!
}

private func randomFood(_ random: inout SeededGenerator) throws -> MealFood {
  // Large often enough that the limit on a meal's energy is met.
  let most = Bool.random(using: &random) ? 2_000 : Energy.mostPerMeal.kilojoules
  return try MealFood(
    name: ["Toast", "Jam"].randomElement(using: &random)!,
    energy: #require(Energy(kilojoules: .random(in: 0...most, using: &random))))
}

struct MealBuilderTests {
  @Test func aNewMealIsEmptyAndItsTypeIsFilledInFromTheTimeAndWhatIsLogged() throws {
    let empty = try started()
    #expect(empty.items.isEmpty)
    #expect(empty.energy == .zero)
    #expect(empty.type == .breakfast)
    #expect(!empty.canSave)
    #expect(!empty.losesOnCancel)
    #expect(try started(logged: [.breakfast]).type == .snack)
    #expect(throws: Meal.FoodsRefusal.noFoods) { try empty.meal(clock: morning) }
  }

  @Test func keepsItsFoodsInOrderAndTellsAlikeOnesApart() throws {
    let toast = try food()
    let jam = try food("Jam", calories: 50)
    var builder = try started([toast, jam, toast])
    #expect(builder.foods == [toast, jam, toast])
    #expect(Set(builder.items.map(\.id)).count == 3)
    let last = builder.items[2].id
    try builder.change(last, to: food(calories: 200))
    #expect(try builder.foods == [toast, jam, food(calories: 200)])
    #expect(builder.items[2].id == last)
    builder.remove(builder.items[0].id)
    #expect(try builder.foods == [jam, food(calories: 200)])
    #expect(builder.energy.calories == 250)
    #expect(builder.canSave)
    #expect(builder.losesOnCancel)
    builder.remove(UUID())
    try builder.change(UUID(), to: toast)
    #expect(builder.items.count == 2)
  }

  @Test func refusesMoreFoodsOrEnergyThanAMealCanHave() throws {
    var full = try started(Array(repeating: food(), count: 30))
    #expect(throws: Meal.FoodsRefusal.tooManyFoods) { try full.add(food()) }
    #expect(full.items.count == 30)

    var heavy = try started([food(calories: 19_900)])
    #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) { try heavy.add(food(calories: 101)) }
    #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) {
      try heavy.add([food(calories: 100), food(calories: 1)])
    }
    #expect(heavy.items.count == 1)
    try heavy.add(food(calories: 100))
    #expect(heavy.energy == .mostPerMeal)
    #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) {
      try heavy.change(heavy.items[1].id, to: food(calories: 101))
    }
    #expect(heavy.energy == .mostPerMeal)
  }

  /// One saved under looser limits can still be brought within them.
  @Test func aMealOverTheLimitCanBeMadeSmaller() throws {
    let huge = try #require(MealFood.saved(name: "A", amount: "", energy: kilojoules(100_000)))
    let old = try #require(
      Meal.saved(
        id: UUID(), type: .lunch, foods: [huge, huge], day: morning.today, loggedAt: morning.now))
    var builder = MealBuilder(changing: old)
    try builder.change(builder.items[0].id, to: food())
    #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) { try builder.meal(clock: morning) }
    builder.remove(builder.items[1].id)
    #expect(try builder.meal(clock: morning).foods == [food()])
  }

  @Test func aSavedMealKeepsItsIdDayAndTimeAndAsksOnlyIfChanged() throws {
    let old = try Meal(type: .dinner, foods: [food(), food("Jam")], clock: morning)
    let later = FixedClock(now: morning.now + 200_000, timeZone: morning.timeZone)
    var builder = MealBuilder(changing: old)
    #expect(builder.foods == old.foods)
    #expect((builder.id, builder.type) == (old.id, .dinner))
    #expect(!builder.losesOnCancel)
    builder.type = .lunch
    #expect(builder.losesOnCancel)
    let new = try builder.meal(clock: later)
    #expect((new.id, new.type) == (old.id, .lunch))
    #expect((new.day, new.loggedAt) == (old.day, old.loggedAt))
    builder.type = .dinner
    #expect(!builder.losesOnCancel)
    builder.remove(builder.items[0].id)
    builder.remove(builder.items[0].id)
    #expect(builder.losesOnCancel)
    #expect(!builder.canSave)
  }

  /// The type is fixed when the meal is started, however long it stays open. The day and time are
  /// those of saving.
  @Test func aMealLeftOpenKeepsItsTypeAndTakesTheDayItIsSaved() throws {
    let builder = try started([food()])
    let nextNoon = FixedClock(now: morning.now + 104_400, timeZone: morning.timeZone)
    let meal = try builder.meal(clock: nextNoon)
    #expect(meal.type == .breakfast)
    #expect((meal.day, meal.loggedAt) == (nextNoon.today, nextNoon.now))
  }

  @Test func theTotalEqualsWhatIsLeft() throws {
    let holds = try checkProperty { random in
      var builder = try started()
      var left: [(id: UUID, food: MealFood)] = []
      for _ in 0..<40 {
        let new = try randomFood(&random)
        let total = left.reduce(0) { $0 + $1.food.energy.kilojoules }
        let at = left.indices.randomElement(using: &random)
        switch (Int.random(in: 0...3, using: &random), at) {
        case (0, let at?):
          builder.remove(left.remove(at: at).id)
        case (1, let at?):
          let after = total - left[at].food.energy.kilojoules + new.energy.kilojoules
          let fits = after <= max(total, Energy.mostPerMeal.kilojoules)
          guard (try? builder.change(left[at].id, to: new)) != nil else {
            if fits { return false }
            continue
          }
          if !fits { return false }
          left[at].food = new
        default:
          let fits =
            left.count < 30 && total + new.energy.kilojoules <= Energy.mostPerMeal.kilojoules
          guard (try? builder.add(new)) != nil else {
            if fits { return false }
            continue
          }
          if !fits { return false }
          left.append((builder.items[builder.items.count - 1].id, new))
        }
        let sum = left.reduce(0) { $0 + $1.food.energy.kilojoules }
        guard builder.foods == left.map(\.food), builder.items.map(\.id) == left.map(\.id),
          builder.energy.kilojoules == sum, builder.canSave != left.isEmpty
        else { return false }
      }
      return true
    }
    #expect(holds)
  }

  @Test func aChosenTypeIsNeverReplaced() throws {
    let holds = try checkProperty { random in
      var builder = try started(logged: Bool.random(using: &random) ? [.breakfast] : [])
      let chosen = MealType.allCases.randomElement(using: &random)!
      builder.type = chosen
      for _ in 0..<10 {
        if Bool.random(using: &random), let item = builder.items.randomElement(using: &random) {
          builder.remove(item.id)
        } else {
          try? builder.add(randomFood(&random))
        }
      }
      let clock = FixedClock(
        now: morning.now + .random(in: 0...1e6, using: &random), timeZone: morning.timeZone)
      let saved = builder.canSave ? try builder.meal(clock: clock).type : chosen
      return builder.type == chosen && saved == chosen
    }
    #expect(holds)
  }

  @Test func anUntouchedEditIsTheSameMeal() throws {
    let holds = try checkProperty { random in
      let meal = savedMeal(&random)
      let builder = MealBuilder(changing: meal)
      let saved = try builder.meal(clock: morning)
      return !builder.losesOnCancel && builder.foods == meal.foods && saved == meal
    }
    #expect(holds)
  }

  @Test @MainActor func savingTwiceSavesOneMeal() async throws {
    let holds = try await checkAsyncProperty(cases: 100) { random in
      var builder = try started()
      for _ in 0..<Int.random(in: 1...5, using: &random) {
        try builder.add(food(calories: .random(in: 0...500, using: &random)))
      }
      let later = FixedClock(
        now: morning.now + .random(in: 0...1e5, using: &random), timeZone: morning.timeZone)
      let store = InMemoryTrackerStore()
      let log = TodayLog(clock: morning) { store }
      let first = try builder.meal(clock: morning)
      try await log.save(first)
      try await log.save(builder.meal(clock: later))
      return await store.read().meals == [first]
    }
    #expect(holds)
  }

  @Test func theDaySaysWhichTypesAreLogged() throws {
    let meals = try [MealType.lunch, .snack, .snack].map {
      try Meal(type: $0, foods: [food()], clock: morning)
    }
    let data = TrackerData(meals: meals)
    #expect(data.summary(on: morning.today).loggedTypes == [.lunch, .snack])
    #expect(data.summary(on: LocalDay(year: 2027, month: 1, day: 1)!).loggedTypes == [])
  }
}
