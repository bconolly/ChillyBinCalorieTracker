import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func typed(_ name: String, _ calories: String) -> TypedMeal {
  var typed = TypedMeal()
  typed.name = name
  typed.energy = calories
  return typed
}

struct DaySummaryTests {
  @Test func holdsOnlyThatDaysMealsOldestFirstAndTheirTotal() throws {
    var clock = noon
    clock.now -= 86_400
    let yesterday = try typed("Soup", "300").meal(clock: clock, logged: [])
    let toast = try typed("Toast", "250").meal(clock: noon, logged: [])
    clock.now = noon.now + 60
    let jam = try typed("Jam", "50").meal(clock: clock, logged: [])

    let summary = TrackerData(meals: [jam, yesterday, toast]).summary(on: noon.today)

    #expect(summary.day == noon.today)
    #expect(summary.meals == [toast, jam])
    #expect(summary.total.calories == 300)
  }

  @Test func aDayWithNoMealsIsEmptyAndTotalsZero() {
    let summary = TrackerData().summary(on: noon.today)
    #expect(summary.meals.isEmpty)
    #expect(summary.total == .zero)
  }
}

struct TypedMealTests {
  @Test func becomesTheMealThatWasTyped() throws {
    let meal = try typed(" Toast ", "250").meal(clock: noon, logged: [])
    #expect(meal.name == "Toast")
    #expect(meal.energy.calories == 250)
    #expect(meal.day == noon.today)
    #expect(meal.loggedAt == noon.now)
  }

  private typealias Case = (String, String, Meal.Refusal?, TypedMeal.EnergyProblem?)

  @Test(
    arguments: [
      ("", "", .noName, .missing),
      ("Toast", "  ", nil, .missing),
      ("Toast", "2.5", nil, .notAllowed),
      ("Toast", "20001", nil, .notAllowed),
      ("", "250", .noName, nil),
      (String(repeating: "a", count: 161), "lots", .nameTooLong, .notAllowed),
    ] as [Case])
  func saysWhatIsWrongWithEachField(
    name: String, calories: String, refusal: Meal.Refusal?, problem: TypedMeal.EnergyProblem?
  ) {
    #expect(throws: TypedMeal.Problems(name: refusal, energy: problem)) {
      try typed(name, calories).meal(clock: noon, logged: [])
    }
  }

  @Test func savingTheSameFormTwiceKeepsOneMeal() async throws {
    let store = InMemoryTrackerStore()
    let form = typed("Toast", "250")
    try await store.save(form.meal(clock: noon, logged: []))
    var later = noon
    later.now += 1
    try await store.save(form.meal(clock: later, logged: []))
    #expect(await store.read().meals.map(\.loggedAt) == [noon.now])
  }

  @Test func aSaveThatFailsSaysSo() async throws {
    let meal = try typed("Toast", "250").meal(clock: noon, logged: [])
    await #expect(throws: StoreError.cannotSave) { try await FullStore().save(meal) }
  }

  @Test func anyTextGivesAMealOrSaysWhatIsWrong() {
    #expect(
      checkProperty { random in
        func text() -> String {
          let pieces = ["a", "1", "0", " ", ",", ".", "-", "\n", "\u{202E}", "\u{301}", "🍕"]
          let length = Int.random(in: 0...200, using: &random)
          return (0..<length).map { _ in pieces.randomElement(using: &random)! }.joined()
        }
        // Text made of anything is almost never a meal, so half the forms are filled in properly.
        if Bool.random(using: &random) {
          let length = Int.random(in: 1...Meal.longestName, using: &random)
          let letters = (0..<length).map { _ in "abcXYZé".randomElement(using: &random)! }
          let calories = Int.random(in: 0...25_000, using: &random)
          let meal = try? typed(String(letters), String(calories)).meal(clock: noon, logged: [])
          return calories <= 20_000 ? meal?.energy.calories == calories : meal == nil
        }
        let form = typed(text(), text())
        do throws(TypedMeal.Problems) {
          let meal = try form.meal(clock: noon, logged: [])
          return meal.id == form.id && meal.energy <= .mostPerMeal && !meal.name.isEmpty
        } catch {
          return error.name != nil || error.energy != nil
        }
      })
  }
}

@MainActor struct TodayLogTests {
  @Test func readsNoDetailsUntilTheyAreSavedWithTheDayTheyWereGiven() async throws {
    let log = TodayLog(clock: noon) { [store = InMemoryTrackerStore()] in store }
    #expect(try await log.profile() == nil)
    let profile = try #require(AboutYouTests.complete().profile)
    try await log.save(profile)
    #expect(try await log.profile() == SavedProfile(profile: profile, weighedOn: noon.today))
  }

  /// The meals are still shown when only the saved details are bad.
  @Test func unreadableDetailsAreReportedAndLeaveTheMealsReadable() async throws {
    let toast = try typed("Toast", "250").meal(clock: noon, logged: [])
    let data = TrackerData(meals: [toast], profile: .failure(.unreadableData))
    let log = TodayLog(clock: noon) { FixedStore(data: data) }
    await #expect(throws: StoreError.unreadableData) { try await log.profile() }
    #expect(try await log.today().meals == [toast])
  }

  @Test func opensTheStoreOnlyWhenAskedAndCanTryAgain() async throws {
    let store = InMemoryTrackerStore()
    var opens = 0
    let log = TodayLog(clock: noon) { () throws(StoreError) in
      opens += 1
      if opens == 1 { throw .cannotOpen }
      return store
    }
    #expect(opens == 0)
    await #expect(throws: StoreError.cannotOpen) { try await log.today() }
    #expect(try await log.today().meals.isEmpty)
    _ = try await log.today()
    #expect(opens == 2)
  }

  @Test func readsBackWhatItSavesAsTodaysMeals() async throws {
    let store = InMemoryTrackerStore()
    let log = TodayLog(clock: noon) { store }
    let toast = try typed("Toast", "250").meal(clock: noon, logged: [])
    try await log.save(toast)
    #expect(try await log.today().meals == [toast])
    #expect(try await log.today().total.calories == 250)
  }

  @Test func movesToTheNewDayOnTheNextRead() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let log = TodayLog(clock: clock) { store }
    try await log.save(typed("Toast", "250").meal(clock: clock, logged: []))
    clock.now += 86_400
    let summary = try await log.today()
    #expect(summary.day == clock.today)
    #expect(summary.meals.isEmpty)
  }

  @Test(arguments: [(82.04, false), (81.9, true)])
  func theWeighingDayMovesOnlyWithTheWeight(kilograms: Double, moved: Bool) async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let log = TodayLog(clock: clock) { store }
    var profile = try #require(AboutYouTests.complete().profile)
    profile.weight = try #require(Weight(kilograms: 82))
    try await log.save(profile)
    let first = clock.today
    clock.now += 86_400
    profile.activity = .mostlyOnFoot
    profile.weight = try #require(Weight(kilograms: kilograms))
    try await log.save(profile)
    let saved = try #require(try await log.profile())
    #expect(saved.profile == profile)
    #expect(saved.weighedOn == (moved ? clock.today : first))
  }

  @Test func saysWhenItCannotReadOrSave() async throws {
    let log = TodayLog(clock: noon) { FullStore() }
    let toast = try typed("Toast", "250").meal(clock: noon, logged: [])
    await #expect(throws: StoreError.cannotSave) { try await log.save(toast) }
    await #expect(throws: StoreError.unreadableData) { try await log.today() }
  }
}

final class MovingClock: Clock {
  var now = noon.now
  var elapsed = Duration.zero
  let timeZone = noon.timeZone
}

/// Cannot be read, and takes nothing more.
struct FullStore: TrackerStore {
  func read() throws(StoreError) -> TrackerData { throw .unreadableData }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}

struct FixedStore: TrackerStore {
  let data: TrackerData
  func read() -> TrackerData { data }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}
