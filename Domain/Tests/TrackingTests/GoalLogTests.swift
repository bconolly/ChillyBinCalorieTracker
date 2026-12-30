import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func person(_ now: Double = 82, height: Double = 170) throws -> Profile {
  try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: height)), gender: .female,
    weight: #require(Weight(kilograms: now)), activity: .mostlySitting)
}

private func plan(_ profile: Profile, to goal: Double, calories: Int) throws -> GoalPlan {
  try GoalPlan(
    profile: profile, goal: #require(Weight(kilograms: goal)),
    target: #require(Energy(calories: calories)))
}

@MainActor struct GoalLogTests {
  @Test func readsNothingBeforeDetailsAndNoGoalBeforeOneIsSaved() async throws {
    let log = TodayLog(clock: noon) { [store = InMemoryTrackerStore()] in store }
    #expect(try await log.details() == nil)
    try await log.save(person())
    let details = try #require(try await log.details())
    #expect(details.saved.profile == (try person()))
    #expect(details.plan == nil)
  }

  @Test func savesAGoalThenANewTargetThenADifferentGoalWeight() async throws {
    let log = TodayLog(clock: noon) { [store = InMemoryTrackerStore()] in store }
    try await log.save(person())
    let first = try plan(person(), to: 74, calories: 1500)
    try await log.save(first)
    #expect(try await log.details()?.plan == first)
    // A lighter weight given later does not move the start of the same goal.
    try await log.save(person(79))
    try await log.save(plan(person(79), to: 74, calories: 1600))
    let retargeted = try #require(try await log.details()?.plan)
    #expect(retargeted.start == first.start)
    #expect(retargeted.target.calories == 1600)
    let other = try plan(person(79), to: 72, calories: 1600)
    try await log.save(other)
    #expect(try await log.details()?.plan == other)
  }

  @Test func changingSavedDetailsNeverChangesTheTarget() async throws {
    let log = TodayLog(clock: noon) { [store = InMemoryTrackerStore()] in store }
    try await log.save(person())
    let saved = try plan(person(), to: 60, calories: 1500)
    try await log.save(saved)
    let taller = try person(100, height: 210)
    try await log.save(taller)
    let details = try #require(try await log.details())
    #expect(details.saved.profile == taller)
    #expect(details.plan == saved)
    #expect(saved.isBelowBMIRange(at: taller.height))
  }

  @Test func readsTheStoreOnceForTheDetailsAndTheGoalTogether() async throws {
    let store = CountingStore()
    let log = TodayLog(clock: noon) { store }
    try await log.save(person())
    let before = await store.reads
    _ = try await log.details()
    #expect(await store.reads == before + 1)
  }

  @Test(arguments: [
    (Result<Growth, StoreError>.success(Growth(points: 70)!), Growth(points: 70)!),
    (.success(Growth()), Growth()), (.failure(.unreadableData), .standing),
  ])
  func detailsCarryTheGrowthToDraw(saved: Result<Growth, StoreError>, drawn: Growth) async throws {
    let profile = SavedProfile(profile: try person(), weighedOn: noon.today)
    let data = TrackerData(profile: .success(profile), growth: saved)
    let log = TodayLog(clock: noon) { FixedGoalStore(data: data) }
    #expect(try await log.details()?.growth == drawn)
  }

  @Test func anUnreadableGoalIsReportedAndLeavesTheMealsReadable() async throws {
    let saved = SavedProfile(profile: try person(), weighedOn: noon.today)
    let data = TrackerData(profile: .success(saved), goal: .failure(.unreadableData))
    let log = TodayLog(clock: noon) { FixedGoalStore(data: data) }
    await #expect(throws: StoreError.unreadableData) { try await log.details() }
    #expect(try await log.today().meals.isEmpty)
  }
}

private struct FixedGoalStore: TrackerStore {
  let data: TrackerData
  func read() -> TrackerData { data }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}

private actor CountingStore: TrackerStore {
  private let kept = InMemoryTrackerStore()
  private(set) var reads = 0

  func read() async -> TrackerData {
    reads += 1
    return await kept.read()
  }

  func requiresUnlock() async -> Bool { await kept.requiresUnlock() }

  func commit(_ changes: [TrackerChange]) async throws(StoreError) {
    try await kept.commit(changes)
  }
}
