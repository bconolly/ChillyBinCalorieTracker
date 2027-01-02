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

  @Test func theSameTapTwiceLogsOneMealAndGivesBackTheOneSaved() async throws {
    let store = InMemoryTrackerStore()
    let clock = MovingClock()
    let again = log(store, clock)
    let old = try meal(on: yesterday)
    let id = UUID()
    let first = try await again.logAgain(old, as: id)
    // By then the time, and with it the type, would be another.
    clock.now += 6 * 3600
    #expect(try await again.logAgain(old, as: id) == first)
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

@MainActor private func points(_ store: InMemoryTrackerStore) async throws -> Int {
  try await store.read().growth.get().points
}

/// A log with a target of 2,000 Cal, on 29/12/2026 at noon.
@MainActor private struct Tracked {
  let store = InMemoryTrackerStore()
  let clock = MovingClock()
  let log: TodayLog

  init() async throws {
    log = TodayLog(clock: clock) { [store] in store }
    try await log.save(plan(2000))
  }

  func eaten(_ calories: Int) throws -> Meal {
    try Meal(name: "Toast", energy: Energy(calories: calories)!, clock: clock, type: .snack)
  }
}

@MainActor struct MissedMealLogTests {
  @Test func earnsNothingOnADateWithNothingLogged() async throws {
    let tracked = try await Tracked()
    try await tracked.log.saveMissed(meal(2000, on: yesterday))
    _ = try await tracked.log.today()
    #expect(try await points(tracked.store) == 0)
    #expect(await tracked.store.read().summary(on: yesterday).total.calories == 2000)
  }

  /// The day is settled with what it had, before anything reads it.
  @Test func earnsNothingOnADayThatWasNotYetClosed() async throws {
    let tracked = try await Tracked()
    try await tracked.log.save(tracked.eaten(500))
    let eatenOn = tracked.clock.today
    tracked.clock.now += 86_400
    try await tracked.log.saveMissed(meal(1500, on: eatenOn))
    _ = try await tracked.log.today()
    #expect(try await points(tracked.store) == 2)
  }

  @Test func savedTwiceIsOneMeal() async throws {
    let tracked = try await Tracked()
    let missed = try meal(on: yesterday)
    try await tracked.log.saveMissed(missed)
    try await tracked.log.saveMissed(missed)
    #expect(await tracked.store.read().meals == [missed])
  }

  /// As one added after the clock has gone back would be. Nothing may be kept for a date that
  /// has not come.
  @Test func oneOfALaterDateIsRefused() async throws {
    let tracked = try await Tracked()
    let later = try meal(on: tracked.clock.today.adding(days: 1))
    await #expect(throws: StoreError.cannotSave) { try await tracked.log.saveMissed(later) }
    #expect(await tracked.store.read().meals.isEmpty)
  }

  @Test func oneWhoseDayIsTodayByNowIsSavedAsAnyMeal() async throws {
    let tracked = try await Tracked()
    try await tracked.log.saveMissed(meal(on: tracked.clock.today))
    #expect(try await points(tracked.store) == 2)
  }

  /// As travel or a changed clock can do. The date holds only the missed meal, or nothing once
  /// that is deleted, and neither may earn for it.
  @Test(arguments: [false, true])
  func theDateCanEarnNothingEvenIfTheClockGoesBackToIt(isDeleted: Bool) async throws {
    let tracked = try await Tracked()
    let missedOn = tracked.clock.today.adding(days: -1)
    let missed = try meal(1000, on: missedOn)
    try await tracked.log.saveMissed(missed)
    if isDeleted { try await tracked.log.delete(missed) }
    tracked.clock.now -= 86_400
    try await tracked.log.save(tracked.eaten(isDeleted ? 2000 : 1000))
    tracked.clock.now += 86_400 * 2
    _ = try await tracked.log.today()
    #expect(try await points(tracked.store) == 0)
  }

  /// Before anything has read the day after, so that it is not closed yet.
  @Test(arguments: [false, true])
  func changingOrDeletingAPastDaysMealEarnsNothing(isDeleted: Bool) async throws {
    let tracked = try await Tracked()
    let small = try tracked.eaten(isDeleted ? 2000 : 500)
    let extra = try tracked.eaten(1000)
    try await tracked.log.save(small)
    if isDeleted { try await tracked.log.save(extra) }
    tracked.clock.now += 86_400
    if isDeleted {
      // Without the extra one the day is no longer over its target, but near it.
      try await tracked.log.delete(extra)
    } else {
      let new = try Meal(
        id: small.id, type: .snack, foods: [food(calories: 2000)], day: small.day,
        loggedAt: small.loggedAt)
      try await tracked.log.change(small, to: new)
    }
    _ = try await tracked.log.today()
    #expect(try await points(tracked.store) == 2)
  }
}

/// One save, as the app makes them.
private typealias Saved = [TrackerChange]

/// Saves of any kind, on a few dates around today, in any order: the clock is not held to run
/// forwards.
private func anySave(_ random: inout SeededGenerator, meals: inout [Meal]) -> Saved {
  let date = today.adding(days: Int.random(in: -4...2, using: &random))
  switch Int.random(in: 0..<6, using: &random) {
  case 0: return [.closeDays(before: date)]
  case 1: return [.noteTarget(date)]
  case 2 where !meals.isEmpty: return [.deleteMeal(meals.randomElement(using: &random)!.id)]
  default:
    let calories = [0, 500, 1000, 2000].randomElement(using: &random)!
    let new = try! meal(calories, on: date, at: Double(meals.count))
    meals.append(new)
    return [.logDay(date), .addMeal(new)]
  }
}

private struct Run {
  var saves: [Saved]
  /// The same with a missed meal saved among them.
  var withMissed: [Saved]
  let missed: Meal
  let place: Int

  /// Whether a meal is logged on the missed meal's date as if it were the current day, later.
  var isLoggedOnLater: Bool {
    saves.dropFirst(place + 1).contains { $0.contains(.logDay(missed.day)) }
  }
}

private func anyRun(_ random: inout SeededGenerator) -> Run {
  var meals: [Meal] = []
  let goal = Goal.notSet.after(.save(try! plan(2000)))!
  var saves: [Saved] = Bool.random(using: &random) ? [[.saveGoal(goal)]] : []
  saves += (0..<Int.random(in: 0...12, using: &random)).map { _ in
    anySave(&random, meals: &meals)
  }
  let then = today.adding(days: Int.random(in: -3...2, using: &random))
  let date = then.adding(days: -Int.random(in: 1...3, using: &random))
  let missed = try! meal([500, 2000].randomElement(using: &random)!, on: date, at: 100)
  let place = Int.random(in: 0...saves.count, using: &random)
  // Without it the days are still closed, as the next read would close them.
  var withMissed = saves
  saves.insert([.closeDays(before: then)], at: place)
  withMissed.insert([.closeDays(before: then), .addMeal(missed)], at: place)
  return Run(saves: saves, withMissed: withMissed, missed: missed, place: place)
}

private func ledger(after saves: [Saved]) -> DayLedger {
  var ledger = DayLedger()
  var meals: [Meal] = []
  var goal = Goal.notSet
  for save in saves {
    ledger = ledger.after(save, on: TrackerData(meals: meals, goal: .success(goal)))
    for change in save {
      if case .addMeal(let meal) = change { meals.append(meal) }
      if case .deleteMeal(let id) = change { meals.removeAll { $0.id == id } }
      if case .saveGoal(let move) = change { goal = move.open }
    }
  }
  return ledger
}

struct MissedMealPropertyTests {
  @Test func aMissedMealNeverAddsGrowthAndTouchesNoOtherDate() {
    #expect(
      checkProperty(cases: 3000) { random in
        let run = anyRun(&random)
        let without = ledger(after: run.saves)
        let with = ledger(after: run.withMissed)
        let others = Set(without.days.keys).union(with.days.keys).subtracting([run.missed.day])
        guard others.allSatisfy({ without.days[$0] == with.days[$0] }),
          with.days[run.missed.day] == .closed
        else { return false }
        let isSame = with.growth == without.growth
        // Only where the clock goes back to its date can it keep something from being earned.
        return run.isLoggedOnLater ? with.growth.points <= without.growth.points : isSame
      })
  }

  @Test func theStoreGrowsNoMoreAndChangesNoOtherDay() async {
    let holds = await checkAsyncProperty { random in
      let run = anyRun(&random)
      let without = InMemoryTrackerStore()
      let with = InMemoryTrackerStore()
      // A delete of a meal that is not there is refused, which leaves nothing behind.
      for save in run.saves { try? await without.commit(save) }
      for save in run.withMissed { try? await with.commit(save) }
      let (old, new) = (await without.read(), await with.read())
      guard let before = try? old.growth.get().points, let after = try? new.growth.get().points
      else { return false }
      let isOthersSame = new.meals.filter { $0.id != run.missed.id } == old.meals
      return isOthersSame && (run.isLoggedOnLater ? after <= before : after == before)
    }
    #expect(holds)
  }
}
