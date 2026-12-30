import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func meal(_ calories: Int, at second: Double = 0) throws -> Meal {
  try Meal(
    id: UUID(), name: "Toast", energy: #require(Energy(calories: calories)), day: noon.today,
    loggedAt: noon.now + second, type: .snack)
}

private func goal(_ calories: Int) throws -> Goal {
  let profile = try #require(AboutYouTests.complete().profile)
  let plan = try GoalPlan(
    profile: profile, goal: #require(Weight(kilograms: profile.weight.kilograms - 5)),
    target: #require(Energy(calories: calories)))
  return .active(plan, quarters: 0)
}

private func summary(
  eaten: Int, goal: Result<Goal, StoreError>, unit: Result<EnergyUnit, StoreError>
) throws -> DaySummary {
  try TrackerData(meals: [meal(eaten)], goal: goal, unit: unit).summary(on: noon.today)
}

struct TodayTargetTests {
  @Test func showsTheTotalAgainstTheSavedDailyEnergy() throws {
    let day = try summary(eaten: 1240, goal: .success(goal(2000)), unit: .success(.calories))
    #expect(day.total.figureText(in: day.unit) == "1,240")
    #expect(day.totalTail == "of 2,000 Cal")
    #expect(day.spokenTotal == "1,240 of 2,000 calories")
    #expect(abs((day.progress ?? 0) - 0.62) < 0.001)
    #expect(!day.needsDailyEnergy)

    let inKilojoules = try summary(
      eaten: 1240, goal: .success(goal(2000)), unit: .success(.kilojoules))
    #expect(inKilojoules.totalTail == "of 8,368 kJ")
    #expect(inKilojoules.spokenTotal == "5,188 of 8,368 kilojoules")
  }

  @Test func goingOverOnlyFillsTheBar() throws {
    let day = try summary(eaten: 2600, goal: .success(goal(2000)), unit: .success(.calories))
    #expect(day.spokenTotal == "2,600 of 2,000 calories")
    #expect(day.progress == 1)
  }

  /// A reached goal is no longer the open one, so it reads the same as no goal.
  @Test func withNoGoalShowsTheTotalAloneAndAsksForOne() throws {
    let day = try summary(eaten: 250, goal: .success(.notSet), unit: .success(.calories))
    #expect(day.totalTail == "Cal")
    #expect(day.spokenTotal == "250 calories")
    #expect(day.progress == nil)
    #expect(day.needsDailyEnergy)
  }

  @Test func aGoalOrUnitThatCannotBeReadStillShowsTheMeals() throws {
    let day = try summary(
      eaten: 250, goal: .failure(.unreadableData), unit: .failure(.unreadableData))
    #expect(day.meals.count == 1)
    #expect(day.unit == .calories)
    #expect(day.totalTail == "Cal")
    // Asking for a new goal would be wrong when there may be one.
    #expect(!day.needsDailyEnergy)
  }

  @Test func aLongListShowsTheNewestUntilMoreIsAskedFor() throws {
    let meals = try (0..<6).map { try meal(100, at: Double($0)) }
    let day = TrackerData(meals: meals).summary(on: noon.today)
    #expect(day.hasMore)
    #expect(day.shownMeals(all: false) == Array(meals.suffix(Rules.mealsFirstShown)))
    #expect(day.shownMeals(all: true) == meals)
    let short = TrackerData(meals: Array(meals.prefix(4))).summary(on: noon.today)
    #expect(!short.hasMore)
    #expect(short.shownMeals(all: false).count == 4)
  }
}

@MainActor struct UnitLogTests {
  @Test func isCaloriesUntilAnotherUnitIsSaved() async throws {
    let log = TodayLog(clock: noon) { [store = InMemoryTrackerStore()] in store }
    #expect(try await log.unit() == .calories)
    try await log.save(.kilojoules)
    #expect(try await log.unit() == .kilojoules)
    #expect(try await log.today().unit == .kilojoules)
  }

  @Test func aUnitThatCannotBeReadIsNotPassedOffAsCalories() async {
    let data = TrackerData(unit: .failure(.unreadableData))
    let log = TodayLog(clock: noon) { FixedStore(data: data) }
    await #expect(throws: StoreError.unreadableData) { try await log.unit() }
  }

  @Test func changingTheUnitNeverChangesStoredEnergy() async throws {
    var random = SeededGenerator(seed: propertySeed())
    for _ in 0..<500 {
      let store = InMemoryTrackerStore()
      let log = TodayLog(clock: noon) { store }
      let kilojoules = Int.random(in: 0...Energy.mostPerMeal.kilojoules, using: &random)
      var eaten = try meal(1)
      eaten = try Meal(
        id: eaten.id, name: eaten.name, energy: #require(Energy(kilojoules: kilojoules)),
        day: eaten.day, loggedAt: eaten.loggedAt, type: eaten.type)
      try await log.save(eaten)
      let profile = try #require(AboutYouTests.complete().profile)
      try await log.save(profile)
      let target = Int.random(
        in: Rules.lowestTarget.kilojoules...Rules.highestTarget.kilojoules, using: &random)
      try await log.save(
        GoalPlan(
          profile: profile, goal: #require(Weight(kilograms: profile.weight.kilograms - 5)),
          target: #require(Energy(kilojoules: target))))
      let before = await store.read()
      for _ in 0..<Int.random(in: 1...4, using: &random) {
        try await log.save(EnergyUnit.allCases.randomElement(using: &random)!)
      }
      let after = await store.read()
      #expect(after.meals == before.meals)
      #expect(after.goal == before.goal)
    }
  }
}
