import Foundation
import TestSupport
import Testing

@testable import Tracking

private func meal(_ calories: Int, clock: some Clock) throws -> Meal {
  try Meal(
    name: "Toast", energy: #require(Energy(calories: calories)), clock: clock, type: .snack)
}

private func plan(_ calories: Int) throws -> GoalPlan {
  try GoalPlan(
    profile: #require(AboutYouTests.complete().profile),
    goal: #require(Weight(kilograms: 60)), target: #require(Energy(calories: calories)))
}

@MainActor private func open(_ clock: MovingClock) -> TodayLog {
  TodayLog(clock: clock) { [store = InMemoryTrackerStore()] in store }
}

@MainActor private func points(_ log: TodayLog) async throws -> Int {
  try await log.today().growth.get().points
}

@MainActor struct DayPointsTests {
  @Test func theFirstMealOfADateEarnsTwoStraightAway() async throws {
    let clock = MovingClock()
    let log = open(clock)
    #expect(try await points(log) == 0)
    let toast = try meal(250, clock: clock)
    try await log.save(toast)
    try await log.save(toast)
    #expect(try await points(log) == 2)
    try await log.delete(toast)
    try await log.save(meal(250, clock: clock))
    #expect(try await points(log) == 2)
  }

  @Test(arguments: [(2000, 3), (2300, 2), (500, 2)])
  func aDayNearItsTargetEarnsOneMoreOnTheNextRead(calories: Int, total: Int) async throws {
    let clock = MovingClock()
    let log = open(clock)
    try await log.save(plan(2000))
    try await log.save(meal(calories, clock: clock))
    #expect(try await points(log) == 2)
    clock.now += 86_400
    #expect(try await points(log) == total)
    #expect(try await points(log) == total)
  }

  /// The day's own target counts: the one in force while it was the current day.
  @Test(arguments: [(3000, 2000, 3), (2000, 3000, 2)])
  func countsTheLastTargetOfTheDayAndNoLaterOne(first: Int, then: Int, total: Int) async throws {
    let clock = MovingClock()
    let log = open(clock)
    try await log.save(plan(first))
    try await log.save(meal(2000, clock: clock))
    try await log.save(plan(then))
    clock.now += 86_400
    try await log.save(plan(5000))
    #expect(try await points(log) == total)
  }

  @Test func aTargetSetAfterTheMealsOfTheDayCounts() async throws {
    let clock = MovingClock()
    let log = open(clock)
    try await log.save(meal(2000, clock: clock))
    try await log.save(plan(2000))
    clock.now += 86_400
    #expect(try await points(log) == 3)
  }

  @Test func withNoTargetThereIsNoExtra() async throws {
    let clock = MovingClock()
    let log = open(clock)
    try await log.save(meal(2000, clock: clock))
    clock.now += 86_400
    #expect(try await points(log) == 2)
    try await log.save(plan(2000))
    #expect(try await points(log) == 2)
  }

  /// A date that already holds a meal, as one saved before growth was kept does, is not empty.
  @Test func mealsSavedWithoutGrowthEarnNothingInHindsight() async throws {
    let clock = MovingClock()
    let store = InMemoryTrackerStore()
    try await store.commit([.addMeal(meal(2000, clock: clock))])
    let log = TodayLog(clock: clock) { store }
    try await log.save(plan(2000))
    #expect(try await points(log) == 0)
    try await log.save(meal(10, clock: clock))
    #expect(try await points(log) == 0)
    clock.now += 86_400
    // The day is over after growth began to be kept.
    #expect(try await points(log) == 1)
  }

  /// Any run of saves, deletes, targets and reads, with the clock set back and forth.
  @Test func pointsFollowTheDatesEarnedWhateverTheClockDoes() async throws {
    let holds = try await checkAsyncProperty(cases: 200) { random in
      let clock = MovingClock()
      let start = clock.now
      let log = open(clock)
      var logged: Set<LocalDay> = []
      var meals: [Meal] = []
      var last = 0
      for _ in 0..<Int.random(in: 0...30, using: &random) {
        clock.now = start + Double(Int.random(in: 0...4, using: &random)) * 86_400
        switch Int.random(in: 0..<4, using: &random) {
        case 0:
          let new = try meal([500, 2000, 4000].randomElement(using: &random)!, clock: clock)
          try await log.save(new)
          logged.insert(new.day)
          meals.append(new)
        case 1 where !meals.isEmpty:
          try await log.delete(meals.remove(at: meals.indices.randomElement(using: &random)!))
        case 2:
          try await log.save(plan(Bool.random(using: &random) ? 2000 : 4000))
        default: break
        }
        let now = try await points(log)
        // Two for each date logged, and at most one more for each.
        guard now >= last, (2 * logged.count...3 * logged.count).contains(now) else {
          return false
        }
        last = now
      }
      return true
    }
    #expect(holds)
  }
}
