import Foundation
import TestSupport
import Testing

@testable import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func weight(_ tenths: Int) throws -> Weight {
  try #require(Weight(kilograms: Double(tenths) / 10))
}

private func person(_ tenths: Int = 820) throws -> Profile {
  try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: 170)), gender: .female,
    weight: weight(tenths), activity: .mostlySitting)
}

/// Built as a saved goal is read, so that any two weights in range can be tried.
private func plan(from start: Int, to goal: Int) throws -> GoalPlan {
  try GoalPlan(
    start: weight(start), goal: weight(goal), target: #require(Energy(calories: 1500)))
}

private func save(_ plan: GoalPlan, over goal: Goal = .notSet) throws -> TrackerChange {
  try .saveGoal(#require(goal.after(.save(plan))))
}

private func grown(_ milestones: Int, from growth: Growth = Growth()) -> Growth {
  (0..<milestones).reduce(growth) { grown, _ in grown.after(.milestone) }
}

/// A person with details and, unless nil, a goal from 82 kg.
@MainActor private func log(to goal: Int? = 740, clock: any Clock = noon) async throws
  -> (log: TodayLog, store: InMemoryTrackerStore)
{
  let store = InMemoryTrackerStore()
  let log = TodayLog(clock: clock) { store }
  try await log.save(person())
  if let goal { try await log.save(plan(from: 820, to: goal)) }
  return (log, store)
}

@MainActor struct WeighInTests {
  @Test func keepsEveryWeighInAndTheNewestIsTheWeightNow() async throws {
    let later = FixedClock(now: instant("2027-01-05T01:00:00Z"), timeZone: noon.timeZone)
    let (first, store) = try await log()
    _ = try await first.record(weight(810))
    _ = try await TodayLog(clock: later) { store }.record(weight(815))
    let data = await store.read()
    let kept = try data.weighIns.get()
    #expect(kept.map(\.weight.tenths) == [810, 815])
    #expect(kept.map(\.day) == [noon.today, later.today])
    #expect(kept.map(\.at) == [noon.now, later.now])
    let now = try #require(try data.profile.get())
    #expect(now.profile == (try person(815)))
    #expect(now.weighedOn == later.today)
  }

  /// Stores give rows back in any order.
  @Test func ordersWeighInsOfOneInstantAndWeightByTheirDay() throws {
    let weighIns = try [28, 29].map { day in
      WeighIn(
        weight: try weight(800), at: noon.now,
        day: try #require(LocalDay(year: 2026, month: 12, day: day)))
    }
    #expect(TrackerData(weighIns: .success(weighIns.reversed())).weighIns == .success(weighIns))
  }

  @Test func keepsAWeightToTheTenthItShows() throws {
    let weighIn = WeighIn(
      weight: try #require(Weight(kilograms: 80.04)), at: noon.now, day: noon.today)
    #expect(weighIn.weight.kilograms == 80)
  }

  /// The goal is 8 kg to lose, so each quarter is 2 kg.
  @Test func oneWeighInCanPassSeveralQuartersAndEachEarnsOnce() async throws {
    let (log, store) = try await log()
    let result = try await log.record(weight(759))
    #expect(result.milestone == .quarter(3))
    #expect(result.growth == GrowthChange(before: Growth(), after: grown(3)))
    #expect(await store.read().growth == .success(grown(3)))
    // Back past them and there again earns nothing.
    for tenths in [820, 759] {
      let again = try await log.record(weight(tenths))
      #expect(again.milestone == nil)
      #expect(again.growth == GrowthChange(before: grown(3), after: grown(3)))
    }
  }

  @Test func reachingTheGoalCountsTheQuartersNotYetEarnedAndTheFourth() async throws {
    let (log, store) = try await log()
    #expect(try await log.record(weight(800)).milestone == .quarter(1))
    let result = try await log.record(weight(730))
    #expect(result.milestone == .goalReached)
    #expect(result.growth == GrowthChange(before: grown(1), after: grown(4)))
    let data = await store.read()
    #expect(data.goal == .success(.notSet))
    #expect(data.growth == .success(grown(4)))
    // The goal has ended, so nothing more is earned.
    #expect(try await log.record(weight(720)).milestone == nil)
    #expect(await store.read().growth == .success(grown(4)))
  }

  @Test func aNewGoalStartsItsOwnQuarters() async throws {
    let (log, store) = try await log()
    _ = try await log.record(weight(780))
    try await log.save(plan(from: 780, to: 700))
    #expect(try await log.record(weight(760)).milestone == .quarter(1))
    #expect(await store.read().growth == .success(grown(3)))
  }

  @Test func withNoGoalAWeightIsKeptAndEarnsNothing() async throws {
    let (log, store) = try await log(to: nil)
    let result = try await log.record(weight(700))
    #expect(result.milestone == nil)
    #expect(result.growth == GrowthChange(before: Growth(), after: Growth()))
    let data = await store.read()
    #expect(try data.weighIns.get().count == 1)
    #expect(data.growth == .success(Growth()))
  }

  @Test func changingTheWeightInAboutYouIsNotAWeighIn() async throws {
    let (log, store) = try await log()
    try await log.save(person(700))
    let data = await store.read()
    #expect(data.weighIns == .success([]))
    #expect(data.growth == .success(Growth()))
    #expect(data.goal == .success(.active(try plan(from: 820, to: 740), quarters: 0)))
  }

  @Test func isRefusedBeforeDetailsAreSaved() async throws {
    let store = InMemoryTrackerStore()
    let log = TodayLog(clock: noon) { store }
    await #expect(throws: StoreError.notFound) { try await log.record(weight(800)) }
    #expect(await store.read() == TrackerData())
  }

  /// Today's near-target point is judged against no target once the goal is reached.
  @Test func reachingTheGoalEndsTheDaysTarget() async throws {
    let (log, store) = try await log()
    let energy = try #require(Energy(calories: 1500))
    try await log.save(
      Meal(
        id: UUID(), name: "Toast", energy: energy, day: noon.today, loggedAt: noon.now, type: .lunch
      ))
    _ = try await log.record(weight(740))
    let before = try await store.read().growth.get()
    let tomorrow = try #require(LocalDay(year: 2027, month: 1, day: 1))
    try await store.commit([.closeDays(before: tomorrow)])
    #expect(await store.read().growth == .success(before))
  }

  @Test func growthThatCannotBeToldStillSendsTheWeighIn() async throws {
    let saved = SavedProfile(profile: try person(), weighedOn: noon.today)
    let store = StubStore(
      data: TrackerData(
        profile: .success(saved),
        goal: .success(.active(try plan(from: 820, to: 740), quarters: 0)),
        growth: .failure(.unreadableData)))
    let result = try await TodayLog(clock: noon) { store }.record(weight(800))
    #expect(result.milestone == .quarter(1))
    #expect(result.growth == nil)
    let weighIn = WeighIn(weight: try weight(800), at: noon.now, day: noon.today)
    #expect(await store.saved == [.recordWeight(weighIn), .noteTarget(noon.today)])
  }

  /// Against quarters worked out here, for weights going any way.
  @Test func eachQuarterCountsOncePerGoalWhateverTheWeightDoes() async {
    let holds = await checkAsyncProperty { random in
      let (start, goal) = (randomTenths(&random), randomTenths(&random))
      guard start != goal else { return true }
      let store = InMemoryTrackerStore()
      let log = TodayLog(clock: noon) { store }
      do {
        try await log.save(person(start))
        try await store.commit([save(plan(from: start, to: goal))])
        var earned = 0
        for _ in 0..<Int.random(in: 1...8, using: &random) {
          // Mostly within reach of the goal, so that quarters are passed one at a time.
          let span = goal - start
          let near = start + span * Int.random(in: -2...9, using: &random) / 8
          let now = min(max(near, 250), 3500)
          let passed = earned == 4 ? 4 : max(earned, min(4, 4 * (start - now) / (start - goal)))
          let result = try await log.record(weight(now))
          let expected: Milestone? =
            passed == earned ? nil : passed == 4 ? .goalReached : .quarter(passed)
          earned = passed
          let growth = await store.read().growth
          guard result.milestone == expected, growth == .success(grown(earned)) else {
            return false
          }
        }
        return true
      } catch {
        return false
      }
    }
    #expect(holds)
  }

  @Test func losingAndGainingMirrorEachOther() async {
    let holds = await checkAsyncProperty { random in
      // Held well inside the range, so that the mirrored weights are in it too.
      let start = Int.random(in: 1500...2500, using: &random)
      let span = Int.random(in: 1...500, using: &random)
      let steps = (0..<Int.random(in: 1...8, using: &random)).map { _ in
        Int.random(in: -span...span * 2, using: &random)
      }
      do {
        var runs: [[WeighInResult]] = []
        for sign in [-1, 1] {
          let store = InMemoryTrackerStore()
          let log = TodayLog(clock: noon) { store }
          try await log.save(person(start))
          try await store.commit([save(plan(from: start, to: start + sign * span))])
          var results: [WeighInResult] = []
          for step in steps {
            results.append(try await log.record(weight(start + sign * step)))
          }
          runs.append(results)
        }
        return runs[0] == runs[1]
      } catch {
        return false
      }
    }
    #expect(holds)
  }

  @Test func theWeighInAndItsGrowthSaveTogetherOrNotAtAll() async {
    let holds = await checkAsyncProperty { random in
      let store = InMemoryTrackerStore()
      do {
        let start = randomTenths(&random)
        let goal = randomTenths(&random)
        guard start != goal else { return true }
        let energy = try #require(Energy(calories: 100))
        let meal = try Meal(
          id: UUID(), name: "Toast", energy: energy, day: noon.today, loggedAt: noon.now,
          type: .lunch)
        let saved = SavedProfile(profile: try person(start), weighedOn: noon.today)
        try await store.commit([.saveProfile(saved), save(plan(from: start, to: goal))])
        try await store.save(meal)
        let before = await store.read()
        let now = Bool.random(using: &random) ? goal : randomTenths(&random)
        let weighIn = WeighIn(weight: try weight(now), at: noon.now, day: noon.today)
        var changes: [TrackerChange] = [.recordWeight(weighIn), .noteTarget(noon.today)]
        changes.insert(.addMeal(meal), at: Int.random(in: 0...2, using: &random))
        do {
          try await store.commit(changes)
          return false
        } catch StoreError.alreadySaved {
          return await store.read() == before
        }
      } catch {
        return false
      }
    }
    #expect(holds)
  }
}

private func randomTenths(_ random: inout SeededGenerator) -> Int {
  Int.random(in: 250...3500, using: &random)
}

private actor StubStore: TrackerStore {
  let data: TrackerData
  private(set) var saved: [TrackerChange] = []

  init(data: TrackerData) {
    self.data = data
  }

  func read() -> TrackerData { data }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) { saved += changes }
}
