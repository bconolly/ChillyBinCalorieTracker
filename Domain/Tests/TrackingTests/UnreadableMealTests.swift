import Foundation
import TestSupport
import Testing

@testable import Tracking

private let day = LocalDay(year: 2027, month: 1, day: 2)!
private let other = LocalDay(year: 2027, month: 1, day: 3)!

private func saved(
  _ name: String = "Toast", kilojoules: Int = 1000, at loggedAt: TimeInterval = 0
) -> Meal? {
  Meal.savedWithoutType(
    id: UUID(), name: name, energy: Energy(kilojoules: kilojoules)!, day: day,
    loggedAt: Date(timeIntervalSince1970: loggedAt), timeZone: .gmt)
}

/// Meals already saved are read by limits of their own, so that the rules for what may be entered
/// can be tightened without losing sight of any.
struct SavedMealTests {
  @Test func readsMealsThatCouldNotBeEnteredNow() throws {
    let long = String(repeating: "a", count: Meal.longestName + 1)
    let meal = try #require(saved(long, kilojoules: Energy.mostPerMeal.kilojoules + 1))
    #expect(meal.name == long)
    #expect(saved("two\nlines")?.name == "two\nlines")
  }

  @Test func refusesOnlyWhatIsDamaged() {
    #expect(saved("") == nil)
    #expect(saved("  ") == nil)
    #expect(saved(String(repeating: "a", count: 4_001)) == nil)
    #expect(saved(kilojoules: 1_000_001) == nil)
    #expect(saved(at: .nan) == nil)
  }

  @Test func readsEveryMealThatCanBeEntered() {
    #expect(
      checkProperty { random in
        let pieces = ["a", "é", " ", "寿", "👩‍🍳", "'"]
        let text = (0..<Int.random(in: 1...200, using: &random))
          .map { _ in pieces.randomElement(using: &random)! }.joined()
        let kilojoules = Int.random(in: 0...Energy.mostPerMeal.kilojoules, using: &random)
        let now = Date()
        guard
          let entered = try? Meal(
            id: UUID(), name: text, energy: Energy(kilojoules: kilojoules)!, day: day,
            loggedAt: now, type: .usual(at: now, in: .current))
        else { return true }
        return Meal.savedWithoutType(
          id: entered.id, name: entered.name, energy: entered.energy, day: day,
          loggedAt: entered.loggedAt, timeZone: .current) == entered
      })
  }
}

struct MissingMealTests {
  private func summary(missing: [LocalDay?]) throws -> DaySummary {
    let goal = try Goal.active(
      GoalPlan(
        profile: #require(AboutYouTests.complete().profile),
        goal: #require(Weight(kilograms: 60)), target: #require(Energy(calories: 2000))),
      quarters: 0)
    let data = try TrackerData(
      meals: [#require(saved(kilojoules: 1046))], goal: .success(goal), unreadableMeals: missing)
    return data.summary(on: day)
  }

  @Test(arguments: [[], [other]] as [[LocalDay?]])
  func aTotalWithAllItsMealsIsShownAsItIs(missing: [LocalDay?]) throws {
    let summary = try summary(missing: missing)
    #expect(summary.totalLead == "")
    #expect(summary.spokenTotal == "250 of 2,000 calories")
    #expect(summary.progress != nil)
  }

  @Test(arguments: [[day], [nil]] as [[LocalDay?]])
  func aTotalThatMayBeShortSaysSoAndHasNoBar(missing: [LocalDay?]) throws {
    let summary = try summary(missing: missing)
    #expect(summary.totalLead == "At least ")
    #expect(summary.spokenTotal == "at least 250 of 2,000 calories")
    #expect(summary.progress == nil)
  }

  @Test func saysHowManyMealsCannotBeReadAndWhenSprigCannot() {
    func notes(_ missing: [LocalDay?], _ growth: Result<Growth, StoreError>) -> [String] {
      TrackerData(growth: growth, unreadableMeals: missing).summary(on: day).notes
    }
    #expect(notes([], .success(Growth())) == [])
    #expect(
      notes([other], .success(Growth())) == [
        "1 saved meal can't be read. Nothing has been deleted."
      ])
    #expect(
      notes([nil, day], .failure(.unreadableData)) == [
        "2 saved meals can't be read. Nothing has been deleted.",
        "Sprig isn't growing for now. Nothing has been deleted.",
      ])
  }

  /// A day's total is near its target, but not all of it is there.
  @Test(arguments: [(nil, 2), (day, 2), (other, 3)] as [(LocalDay?, Int)])
  func aDayThatMayBeMissingAMealEarnsNoExtra(missing: LocalDay?, points: Int) throws {
    let near = DayLedger(
      growth: Growth().after(.firstMealOfDay),
      days: [day: .logged(target: Energy(kilojoules: 8000))])
    let held = try TrackerData(
      meals: [#require(saved(kilojoules: 8000))], unreadableMeals: [missing])
    #expect(near.after([.closeDays(before: other)], on: held).growth.points == points)
  }

  @Test func aDateWithOnlyAnUnreadableMealIsNotEmpty() {
    let held = TrackerData(unreadableMeals: [day])
    #expect(DayLedger().after([.logDay(day)], on: held).growth.points == 0)
    #expect(DayLedger().after([.logDay(other)], on: held).growth.points == 2)
  }
}

/// Keeps what it is given to save.
private actor DamagedStore: TrackerStore {
  let data: TrackerData
  private(set) var saved: [TrackerChange] = []

  init(_ data: TrackerData) { self.data = data }
  func read() -> TrackerData { data }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) { saved += changes }
}

@MainActor struct UnreadableDetailsTests {
  private let clock = MovingClock()

  @Test func areToldApartFromOtherFailures() async throws {
    let damaged = DamagedStore(TrackerData(profile: .failure(.unreadableData)))
    #expect(await TodayLog(clock: clock) { damaged }.goalBesideUnreadableDetails() == false)
    let goal = DamagedStore(TrackerData(goal: .failure(.unreadableData)))
    #expect(await TodayLog(clock: clock) { goal }.goalBesideUnreadableDetails() == nil)
    let shut = TodayLog(clock: clock) { () throws(StoreError) in throw .cannotOpen }
    #expect(await shut.goalBesideUnreadableDetails() == nil)
  }

  /// So that the form that replaces them does not offer a goal that is there already.
  @Test func sayWhetherAGoalIsSavedBesideThem() async throws {
    let plan = try GoalPlan(
      profile: #require(AboutYouTests.complete().profile),
      goal: #require(Weight(kilograms: 60)), target: #require(Energy(calories: 2000)))
    let store = DamagedStore(
      TrackerData(
        profile: .failure(.unreadableData), goal: .success(.active(plan, quarters: 0))))
    #expect(await TodayLog(clock: clock) { store }.goalBesideUnreadableDetails() == true)
  }

  @Test func areReplacedOnlyWhenAskedForByName() async throws {
    let store = DamagedStore(TrackerData(profile: .failure(.unreadableData)))
    let log = TodayLog(clock: clock) { store }
    let profile = try #require(AboutYouTests.complete().profile)
    await #expect(throws: StoreError.unreadableData) { try await log.save(profile) }
    #expect(await store.saved.isEmpty)
    try await log.replaceDetails(profile)
    let expected = SavedProfile(profile: profile, weighedOn: clock.today)
    #expect(await store.saved == [.replaceProfile(expected)])
  }
}
