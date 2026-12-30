import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func typed(_ name: String, _ calories: String) -> TypedMeal {
  var typed = TypedMeal()
  typed.name = name
  typed.calories = calories
  return typed
}

struct DaySummaryTests {
  @Test func holdsOnlyThatDaysMealsOldestFirstAndTheirTotal() throws {
    var clock = noon
    clock.now -= 86_400
    let yesterday = try typed("Soup", "300").meal(clock: clock)
    let toast = try typed("Toast", "250").meal(clock: noon)
    clock.now = noon.now + 60
    let jam = try typed("Jam", "50").meal(clock: clock)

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
    let meal = try typed(" Toast ", "250").meal(clock: noon)
    #expect(meal.name == "Toast")
    #expect(meal.energy.calories == 250)
    #expect(meal.day == noon.today)
    #expect(meal.loggedAt == noon.now)
  }

  private typealias Case = (String, String, Meal.Refusal?, TypedMeal.CaloriesProblem?)

  @Test(
    arguments: [
      ("", "", .noName, .missing),
      ("Toast", "  ", nil, .missing),
      ("Toast", "2.5", nil, .notAllowed),
      ("Toast", "20001", nil, .notAllowed),
      ("", "250", .noName, nil),
      (String(repeating: "a", count: 41), "lots", .nameTooLong, .notAllowed),
    ] as [Case])
  func saysWhatIsWrongWithEachField(
    name: String, calories: String, refusal: Meal.Refusal?, problem: TypedMeal.CaloriesProblem?
  ) {
    #expect(throws: TypedMeal.Problems(name: refusal, calories: problem)) {
      try typed(name, calories).meal(clock: noon)
    }
  }

  @Test func savingTheSameFormTwiceKeepsOneMeal() async throws {
    let store = InMemoryTrackerStore()
    let form = typed("Toast", "250")
    try await store.save(form.meal(clock: noon))
    var later = noon
    later.now += 1
    try await store.save(form.meal(clock: later))
    #expect(await store.read().meals.map(\.loggedAt) == [noon.now])
  }

  @Test func aSaveThatFailsSaysSo() async throws {
    let meal = try typed("Toast", "250").meal(clock: noon)
    await #expect(throws: StoreError.cannotSave) { try await FullStore().save(meal) }
  }

  @Test func anyTextGivesAMealOrSaysWhatIsWrong() {
    #expect(
      checkProperty { random in
        func text() -> String {
          let pieces = ["a", "1", "0", " ", ",", ".", "-", "\n", "\u{202E}", "\u{301}", "🍕"]
          let length = Int.random(in: 0...60, using: &random)
          return (0..<length).map { _ in pieces.randomElement(using: &random)! }.joined()
        }
        let form = typed(text(), text())
        do throws(TypedMeal.Problems) {
          let meal = try form.meal(clock: noon)
          return meal.id == form.id && meal.energy <= .mostPerMeal && !meal.name.isEmpty
        } catch {
          return error.name != nil || error.calories != nil
        }
      })
  }
}

private struct FullStore: TrackerStore {
  func read() -> TrackerData { TrackerData() }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}
