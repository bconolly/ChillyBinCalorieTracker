import Foundation
import TestSupport
import Testing

@testable import Tracking

private let today = day("29/12/2026")
private let yesterday = day("28/12/2026")

private func food(calories: Int = 100) throws -> MealFood {
  try MealFood(name: "Toast", energy: #require(Energy(calories: calories)))
}

private func meal(
  _ calories: Int = 100, on date: LocalDay, type: MealType = .snack, at: Double = 0
) throws -> Meal {
  try Meal(
    id: UUID(), type: type, foods: [food(calories: calories)], day: date,
    loggedAt: Date(timeIntervalSince1970: at))
}

@MainActor private func log(
  _ store: InMemoryTrackerStore, _ clock: MovingClock
) -> TodayLog {
  TodayLog(clock: clock) { store }
}

struct MissedMealBuilderTests {
  @Test(
    arguments: [
      ([] as Set, MealType.breakfast), ([.breakfast], .lunch), ([.lunch], .breakfast),
      ([.breakfast, .lunch], .dinner), ([.breakfast, .dinner], .lunch),
      ([.breakfast, .lunch, .dinner], .snack), ([.snack], .breakfast),
    ] as [(Set<MealType>, MealType)])
  func theTypeStartsAsTheFirstMealTheDayLacks(logged: Set<MealType>, type: MealType) {
    #expect(MealBuilder(missedOn: yesterday, logged: logged).type == type)
  }

  /// Saved at noon days later, which would fill in lunch for a meal eaten then.
  @Test func itsDayStaysWhatItStartedAsAndItsTimeIsThatOfSaving() throws {
    let clock = MovingClock()
    var builder = MealBuilder(missedOn: yesterday, logged: [.breakfast, .lunch])
    try builder.add(food())
    clock.now += 86_400 * 3
    let meal = try builder.meal(clock: clock)
    #expect(meal.day == yesterday)
    #expect(meal.loggedAt == clock.now)
    #expect(meal.type == .dinner)
    #expect(meal.id == builder.id)
    #expect(builder.missedOn == yesterday)
  }

  @Test func isRefusedAsAnyMealIs() {
    let builder = MealBuilder(missedOn: yesterday, logged: [])
    #expect(throws: Meal.FoodsRefusal.noFoods) { try builder.meal(clock: MovingClock()) }
  }
}

@MainActor struct PastDayLogTests {
  @Test func readsAPastDayAndTheHistory() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let old = try meal(250, on: clock.today.adding(days: -3))
    try await store.commit([.addMeal(old)])
    let past = log(store, clock)
    let summary = try await past.summary(on: old.day)
    #expect(summary.meals == [old])
    #expect(summary.total.calories == 250)
    let history = try await past.history()
    #expect(history == (await store.read()).history(on: clock.today))
    #expect(history.days.first { $0.day == old.day }?.mealCount == 1)
  }

  @Test func aMealLoggedAgainIsANewOneForTodayWithItsTypeFilledIn() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let again = log(store, clock)
    let old = try meal(250, on: clock.today.adding(days: -3), type: .dinner)
    try await store.commit([.addMeal(old)])
    let first = try await again.logAgain(old)
    // Noon, and lunch is then logged already.
    let second = try await again.logAgain(old)
    #expect(first.id != old.id && second.id != first.id)
    #expect(first.foods == old.foods)
    #expect(first.day == clock.today && first.loggedAt == clock.now)
    #expect([first.type, second.type] == [.lunch, .snack])
    #expect(try await again.today().meals.count == 2)
  }

  @Test func theSameTapTwiceLogsOneMeal() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let again = log(store, clock)
    let old = try meal(on: yesterday)
    let id = UUID()
    _ = try await again.logAgain(old, as: id)
    _ = try await again.logAgain(old, as: id)
    #expect(await store.read().meals.map(\.id) == [id])
  }

  /// One saved under looser limits may be too large to enter now.
  @Test func aMealTooLargeToEnterNowIsRefusedAndNothingIsSaved() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let food = try #require(
      MealFood.saved(name: "Feast", amount: "", energy: Energy(kilojoules: 900_000)!))
    let old = try #require(
      Meal.saved(
        id: UUID(), type: .dinner, foods: [food], day: yesterday, loggedAt: clock.now))
    await #expect(throws: Meal.FoodsRefusal.tooMuchEnergy) {
      _ = try await log(store, clock).logAgain(old)
    }
    #expect(await store.read().meals.isEmpty)
  }
}
