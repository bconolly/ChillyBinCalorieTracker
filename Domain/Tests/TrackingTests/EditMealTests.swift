import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

/// Shown as 239 Cal, which typed back in would be 1,000 kJ.
private func soup(
  kilojoules: Int = 1002, on day: LocalDay = noon.today, secondsAgo: Int = 0
) throws -> Meal {
  try Meal(
    id: UUID(), name: "Soup", energy: #require(Energy(kilojoules: kilojoules)), day: day,
    loggedAt: noon.now - Double(secondsAgo), type: .snack)
}

struct EditMealTests {
  @Test(arguments: [(EnergyUnit.calories, "239"), (.kilojoules, "1002")])
  func opensFilledInWithWhatIsSaved(unit: EnergyUnit, figure: String) throws {
    let form = EditMeal(try soup(), unit: unit)
    #expect(form.typed.name == "Soup")
    #expect(form.typed.energy == figure)
    #expect(form.typed.unit == unit)
  }

  @Test(arguments: EnergyUnit.allCases)
  func savedUntouchedItIsTheSameMeal(unit: EnergyUnit) throws {
    let meal = try soup()
    #expect(try EditMeal(meal, unit: unit).changed() == meal)
  }

  @Test func aNewNameLeavesTheEnergyAsItIsStored() throws {
    var form = EditMeal(try soup())
    form.typed.name = " Lentil soup "
    let changed = try form.changed()
    #expect(changed.name == "Lentil soup")
    #expect(changed.energy.kilojoules == 1002)
  }

  @Test func aNewFigureIsReadInTheUnitAndTheMealKeepsItsIdDayAndTime() throws {
    let meal = try soup(on: #require(LocalDay(year: 2026, month: 12, day: 1)))
    var form = EditMeal(meal, unit: .kilojoules)
    form.typed.energy = "1,500"
    let changed = try form.changed()
    #expect(changed.energy.kilojoules == 1500)
    #expect(changed.id == meal.id)
    #expect(changed.day == meal.day)
    #expect(changed.loggedAt == meal.loggedAt)
  }

  @Test func isCheckedAsATypedMealIs() throws {
    var form = EditMeal(try soup())
    form.typed.name = " "
    form.typed.energy = "lots"
    #expect(throws: TypedMeal.Problems(name: .noName, energy: .notAllowed)) { try form.changed() }
  }

  /// A save or delete can finish after its screen was left and another meal's opened.
  @Test func closingAMealLeavesAnotherMealsScreenOpen() throws {
    let (mine, other) = try (soup(), soup())
    var open: Meal? = other
    open.close(mine)
    #expect(open == other)
    open = mine
    open.close(mine)
    #expect(open == nil)
  }

  /// Two openings of one screen show the same, and are told apart by their ids alone.
  @Test func closingAnEarlierOpeningLeavesTheLaterOneOpen() {
    struct Opening: Identifiable, Equatable {
      let id: Int
    }
    var open: Opening? = Opening(id: 2)
    open.close(Opening(id: 1))
    #expect(open == Opening(id: 2))
    open.close(Opening(id: 2))
    #expect(open == nil)
  }

  /// Also that the total always equals what is left, whatever is changed or deleted, again and
  /// again.
  @Test @MainActor func onlyTheChosenMealChanges() async throws {
    let holds = try await checkAsyncProperty { random in
      let days = [noon.today, LocalDay(year: 2026, month: 12, day: 28)!]
      let meals = try (0..<Int.random(in: 1...6, using: &random)).map { _ in
        try soup(
          kilojoules: .random(in: 0...5000, using: &random),
          on: days.randomElement(using: &random)!, secondsAgo: .random(in: 1...5000, using: &random)
        )
      }
      let store = InMemoryTrackerStore()
      try await store.commit(meals.map(TrackerChange.addMeal))
      let log = TodayLog(clock: noon) { store }
      var left = Dictionary(uniqueKeysWithValues: meals.map { ($0.id, $0) })
      for _ in 0..<6 {
        // Now and then one that is gone, which must not come back.
        let chosen = meals.randomElement(using: &random)!
        let old = left[chosen.id] ?? chosen
        if Bool.random(using: &random) {
          try await log.delete(old)
          left[old.id] = nil
        } else {
          var form = EditMeal(old, unit: EnergyUnit.allCases.randomElement(using: &random)!)
          if Bool.random(using: &random) { form.typed.name = "Stew" }
          let isRetyped = Bool.random(using: &random)
          if isRetyped {
            form.typed.energy = String(Int.random(in: 0...3000, using: &random))
          }
          let new = try form.changed()
          guard new.day == old.day, new.loggedAt == old.loggedAt,
            isRetyped || new.energy == old.energy
          else { return false }
          try await log.change(old, to: new)
          if left[old.id] != nil { left[old.id] = new }
        }
        let expected = TrackerData(meals: Array(left.values))
        let kept = await store.read()
        let total = try await log.today().total.kilojoules
        let sum = left.values.filter { $0.day == noon.today }
          .reduce(0) { $0 + $1.energy.kilojoules }
        guard kept == expected, total == sum else { return false }
      }
      return true
    }
    #expect(holds)
  }
}

@MainActor struct ChangeMealLogTests {
  @Test func savingAMealAsItWasWritesNothing() async throws {
    let meal = try soup()
    let log = TodayLog(clock: noon) { RefusingStore() }
    try await log.change(meal, to: meal)
  }

  @Test func deletingTwiceAndSavingWhatWasDeletedDoNothing() async throws {
    let store = InMemoryTrackerStore()
    let log = TodayLog(clock: noon) { store }
    let meal = try soup()
    try await log.save(meal)
    try await log.delete(meal)
    try await log.delete(meal)
    var form = EditMeal(meal)
    form.typed.name = "Stew"
    try await log.change(meal, to: form.changed())
    #expect(await store.read().meals.isEmpty)
  }

  @Test func aChangeOrDeleteThatFailsSaysSo() async throws {
    let meal = try soup()
    let log = TodayLog(clock: noon) { RefusingStore() }
    var form = EditMeal(meal)
    form.typed.name = "Stew"
    let new = try form.changed()
    await #expect(throws: StoreError.cannotSave) { try await log.change(meal, to: new) }
    await #expect(throws: StoreError.cannotSave) { try await log.delete(meal) }
  }
}

private struct RefusingStore: TrackerStore {
  func read() -> TrackerData { TrackerData() }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}
