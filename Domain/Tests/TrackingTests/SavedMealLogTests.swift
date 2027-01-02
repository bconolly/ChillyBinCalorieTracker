import Foundation
import TestSupport
import Testing

@testable import Tracking

private func food(_ name: String = "Toast", calories: Int = 100) throws -> MealFood {
  try MealFood(name: name, energy: Energy(calories: calories)!)
}

extension NoonLog {
  var yesterday: LocalDay { clock.today.adding(days: -1) }

  func meal(_ foods: [MealFood], type: MealType = .dinner) throws -> Meal {
    try Meal(
      id: UUID(), type: type, foods: foods, day: yesterday,
      loggedAt: clock.now - 86_400)
  }

  /// A saved meal of one food, kept a moment after the one before.
  func kept(_ name: String, calories: Int = 100) async throws -> SavedMeal {
    clock.now += 1
    return try await log.keep(meal([food(name, calories: calories)]), as: name).saved
  }

  func names() async throws -> [String] {
    try await log.savedMeals().all.map(\.name)
  }

  func points() async throws -> Int {
    try await store.read().growth.get().points
  }
}

/// The store of a log whose saved meals cannot be read at all.
private struct SavedMealsUnreadable: TrackerStore {
  let store: InMemoryTrackerStore

  func read() async -> TrackerData {
    let held = await store.read()
    return TrackerData(
      meals: held.meals, profile: held.profile, goal: held.goal, unit: held.unit,
      growth: held.growth, weighIns: held.weighIns, savedMeals: .failure(.unreadableData))
  }

  func requiresUnlock() async -> Bool { await store.requiresUnlock() }

  func commit(_ changes: [TrackerChange]) async throws(StoreError) {
    try await store.commit(changes)
  }
}

@MainActor struct SavedMealLogTests {
  @Test func keepingAMealLogsNothing() async throws {
    let tracked = try await NoonLog()
    let meal = try tracked.meal([food(), food("Banana")])
    let kept = try await tracked.log.keep(meal, as: "Toast and banana")
    #expect(kept == .added(kept.saved))
    #expect(kept.saved.foods == meal.foods)
    #expect(kept.saved.lastUsed == tracked.clock.now)
    #expect(await tracked.store.read().meals.isEmpty)
    #expect(try await tracked.points() == 0)
  }

  @Test func theSameFoodsAreNotKeptTwice() async throws {
    let tracked = try await NoonLog()
    let meal = try tracked.meal([food(), food("Banana")])
    let first = try await tracked.log.keep(meal, as: "One").saved
    for id in [first.id, UUID()] {
      let again = try await tracked.log.keep(meal, as: "Two", id: id)
      #expect(again == .alreadyKept(first))
    }
    #expect(try await tracked.names() == ["One"])
    // In another order they are another meal.
    _ = try await tracked.log.keep(tracked.meal(meal.foods.reversed()), as: "Two")
    #expect(try await tracked.names().count == 2)
  }

  @Test func refusesANameThatCannotBeKeptAndMoreThanThereIsRoomFor() async throws {
    let tracked = try await NoonLog()
    let meal = try tracked.meal([food()])
    await #expect(throws: SavedMeal.Refusal.name(.noName)) {
      try await tracked.log.keep(meal, as: " ")
    }
    for number in 1...Rules.mostSavedMeals {
      _ = try await tracked.kept("Meal \(number)")
    }
    await #expect(throws: SavedMeal.Refusal.full) { try await tracked.kept("One more") }
    #expect(try await tracked.names().count == 100)
    #expect(SavedMeal.Refusal.fullWords.contains("100"))
  }

  @Test func renamingAndRemovingChangeNoLoggedMeal() async throws {
    let tracked = try await NoonLog()
    let kept = try await tracked.kept("Toast")
    let logged = try await tracked.log.add(kept)
    try await tracked.log.rename(kept, to: "Early toast")
    #expect(try await tracked.names() == ["Early toast"])
    await #expect(throws: SavedMeal.Refusal.name(.noName)) {
      try await tracked.log.rename(kept, to: "")
    }
    try await tracked.log.remove(kept)
    try await tracked.log.remove(kept)
    #expect(try await tracked.names().isEmpty)
    #expect(await tracked.store.read().meals == [logged])
    await #expect(throws: StoreError.notFound) { try await tracked.log.rename(kept, to: "a") }
    await #expect(throws: StoreError.notFound) { try await tracked.log.add(kept) }
  }

  @Test func mealsThatCannotBeReadStopOnlyMyMeals() async throws {
    let tracked = try await NoonLog()
    let toast = try await tracked.kept("Toast")
    let broken = TodayLog(clock: tracked.clock) { [store = tracked.store] in
      SavedMealsUnreadable(store: store)
    }
    let list = try await broken.savedMeals()
    #expect(list.all.isEmpty && list.onPanel.isEmpty && list.seeAll == nil)
    #expect(list.keeping(toast.foods) == nil)
    #expect(list.note == "My meals can't be read. Nothing has been deleted.")
    let meal = try tracked.meal([food("Eggs")])
    let refused = StoreError.unreadableData
    await #expect(throws: refused) { try await broken.keep(meal, as: "Eggs") }
    await #expect(throws: refused) { try await broken.rename(toast, to: "Early toast") }
    await #expect(throws: refused) { try await broken.remove(toast) }
    await #expect(throws: refused) { try await broken.add(toast) }
    await #expect(throws: refused) { try await broken.add(toast, missedOn: tracked.yesterday) }
    // Ordinary meals are logged, changed and logged again as ever.
    let logged = try await broken.logAgain(meal)
    let changed = try Meal(
      id: logged.id, type: logged.type, foods: [food("Jam")], day: logged.day,
      loggedAt: logged.loggedAt)
    try await broken.change(logged, to: changed)
    #expect(try await broken.today().meals == [changed])
    let again = try await broken.logAgain(changed)
    #expect(try await broken.today().meals.contains(again))
    #expect(try await tracked.log.savedMeals().all == [toast])
  }

  @Test func addingOneToTodayFillsInItsTypeAndPutsItFirst() async throws {
    let tracked = try await NoonLog()
    let toast = try await tracked.kept("Toast")
    _ = try await tracked.kept("Porridge")
    tracked.clock.now += 1
    let first = try await tracked.log.add(toast)
    let second = try await tracked.log.add(toast)
    #expect([first.type, second.type] == [.lunch, .snack])
    #expect(first.foods == toast.foods && first.day == tracked.clock.today)
    #expect(try await tracked.names() == ["Toast", "Porridge"])
    #expect(try await tracked.log.savedMeals().all.first?.lastUsed == tracked.clock.now)
    #expect(try await tracked.points() == 2)
  }

  @Test func oneJustKeptOrUsedIsFirstWithTheClockSetBack() async throws {
    let tracked = try await NoonLog()
    let toast = try await tracked.kept("Toast")
    _ = try await tracked.kept("Porridge")
    tracked.clock.now -= 3600
    let logged = try await tracked.log.add(toast)
    #expect(logged.loggedAt == tracked.clock.now)
    #expect(try await tracked.names() == ["Toast", "Porridge"])
    tracked.clock.now -= 3600
    _ = try await tracked.kept("Eggs")
    #expect(try await tracked.names() == ["Eggs", "Toast", "Porridge"])
  }

  @Test func anIdKeepsOnlyTheFoodsItWasFirstKeptWith() async throws {
    let tracked = try await NoonLog()
    let id = UUID()
    let first = try await tracked.log.keep(tracked.meal([food()]), as: "One", id: id).saved
    let again = try await tracked.log.keep(tracked.meal([food("Banana")]), as: "Two", id: id)
    #expect(again == .alreadyKept(first))
    #expect(try await tracked.log.savedMeals().all == [first])
  }

  @Test func theSameTapTwiceAddsOneMeal() async throws {
    let tracked = try await NoonLog()
    let toast = try await tracked.kept("Toast")
    let id = UUID()
    let first = try await tracked.log.add(toast, as: id)
    let used = try await tracked.log.savedMeals()
    tracked.clock.now += 3600
    // Even once it has been taken out of the saved meals.
    #expect(try await tracked.log.add(toast, as: id) == first)
    #expect(try await tracked.log.savedMeals() == used)
    try await tracked.log.remove(toast)
    #expect(try await tracked.log.add(toast, as: id) == first)
    #expect(await tracked.store.read().meals == [first])
  }

  @Test func addingOneToAMissedDayEarnsNothing() async throws {
    let tracked = try await NoonLog()
    let feast = try await tracked.kept("Feast", calories: 2000)
    _ = try await tracked.kept("Toast")
    tracked.clock.now += 1
    let missed = try await tracked.log.add(feast, missedOn: tracked.yesterday)
    #expect(missed.day == tracked.yesterday && missed.type == .breakfast)
    #expect(missed.loggedAt == tracked.clock.now)
    _ = try await tracked.log.today()
    #expect(try await tracked.points() == 0)
    #expect(try await tracked.names() == ["Feast", "Toast"])
    await #expect(throws: StoreError.cannotSave) {
      try await tracked.log.add(feast, missedOn: tracked.clock.today.adding(days: 1))
    }
    // A day that is today by now is added to as today is.
    let today = try await tracked.log.add(feast, missedOn: tracked.clock.today)
    #expect(today.type == .lunch)
    #expect(try await tracked.points() == 2)
  }

  @Test func changingAndRemovingNeverChangeWhatWasLoggedAndUsingLogsExactlyItsFoods() async {
    let holds = await checkAsyncProperty(cases: 200) { random in
      let tracked = try! await NoonLog()
      var logged: [Meal] = []
      for step in 0..<Int.random(in: 1...12, using: &random) {
        let kept = (try? await tracked.log.savedMeals().all) ?? []
        tracked.clock.now += 1
        switch (Int.random(in: 0..<4, using: &random), kept.randomElement(using: &random)) {
        case (0, let one?):
          guard let meal = try? await tracked.log.add(one) else { return false }
          guard meal.foods == one.foods else { return false }
          guard (try? await tracked.names().first) == one.name else { return false }
          logged.append(meal)
        case (1, let one?): try? await tracked.log.rename(one, to: "Name \(step)")
        case (2, let one?): try? await tracked.log.remove(one)
        default: _ = try? await tracked.kept("Meal \(step)", calories: step)
        }
        guard await tracked.store.read().meals == logged else { return false }
      }
      return true
    }
    #expect(holds)
  }
}
