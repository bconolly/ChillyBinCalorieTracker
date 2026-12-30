// Also compiled into the app's tests, which hold the real store to the same rules.
import Foundation
import Tracking

public struct ContractBroken: Error {
  public let what: String
}

/// What every `TrackerStore` must do, tried with generated sets of changes. `store` starts empty.
/// Returns what it should hold at the end, to compare after it is reopened.
public func checkTrackerStoreContract(
  _ store: some TrackerStore, sets: Int = 200, seed: UInt64 = propertySeed()
) async throws -> TrackerData {
  report("store contract: PROPERTY_SEED=\(seed)")
  var random = SeededGenerator(seed: seed)
  try await checkRefusesAWeighInWithNoDetails(store, &random)
  var saved: [Meal] = []
  var details: SavedProfile?
  var goal = Goal.notSet
  var unit = EnergyUnit.calories
  var requiresUnlock = false
  var ledger = DayLedger()
  var weighIns: [WeighIn] = []
  func holding() -> TrackerData {
    TrackerData(
      meals: saved, profile: .success(details), goal: .success(goal), unit: .success(unit),
      growth: .success(ledger.growth), weighIns: .success(weighIns))
  }
  for index in 0...sets {
    // The first pass saves nothing, to see that an empty store reads as empty.
    var (changes, meals) = try randomMealChanges(&random, on: saved, any: index > 0)
    // Some sets give new details, now and then twice, when the later ones are kept.
    var given: SavedProfile?
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      let new = SavedProfile(profile: randomProfile(&random), weighedOn: randomDay(&random))
      changes.append(
        Bool.random(using: &random) ? .saveProfile(new) : .replaceProfile(new))
      given = new
    }
    // Some sets move the goal on, now and then more than once.
    var moved = goal
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      guard let change = moved.after(randomGoalEvent(&random, on: moved)) else { continue }
      changes.append(.saveGoal(change))
      moved = change.open
    }
    // Once there are details, some sets record weights, now and then more than once.
    var weighed: [WeighIn] = []
    var latest = given ?? details
    for _ in 0..<(latest == nil ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      let new = randomWeighIn(&random, on: moved)
      changes.append(.recordWeight(new))
      weighed.append(new)
      latest = latest?.weighed(new)
      moved = moved.after(.weighIn(new.weight))?.open ?? moved
    }
    // Some sets change the unit, now and then more than once.
    var shown = unit
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      shown = EnergyUnit.allCases.randomElement(using: &random) ?? shown
      changes.append(.saveUnit(shown))
    }
    // Some sets move the lock's switch, now and then more than once.
    var locks = requiresUnlock
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      locks = Bool.random(using: &random)
      changes.append(.saveRequiresUnlock(locks))
    }
    addDayChanges(&random, to: &changes, any: index > 0)
    // Some sets have one change that the store must refuse, somewhere among the others.
    var expected: StoreError?
    if Int.random(in: 0..<4, using: &random) == 0 {
      expected = try addBadChange(&random, to: &changes, on: saved)
    }
    var refusal: StoreError?
    do { try await store.commit(changes) } catch { refusal = error }
    guard refusal == expected else {
      throw ContractBroken(what: "set \(index) gave \(String(describing: refusal))")
    }
    if expected == nil {
      ledger = ledger.after(changes, on: holding())
      saved = meals
      details = latest
      weighIns += weighed
      goal = moved
      unit = shown
      requiresUnlock = locks
    }
    let isLocking = try await store.requiresUnlock()
    guard try await store.read() == holding(), isLocking == requiresUnlock else {
      throw ContractBroken(what: "after set \(index) the store does not hold what was saved")
    }
  }
  return holding()
}

/// `store` starts empty and is left so.
private func checkRefusesAWeighInWithNoDetails(
  _ store: some TrackerStore, _ random: inout SeededGenerator
) async throws {
  var refusal: StoreError?
  do {
    try await store.commit([.recordWeight(randomWeighIn(&random, on: .notSet))])
  } catch { refusal = error }
  let held = try await store.read()
  guard refusal == .notFound, held == TrackerData() else {
    throw ContractBroken(what: "a weigh-in with no details was not refused, or left something")
  }
}

/// Puts in changes that move growth, mostly on the dates of the set's own meals.
private func addDayChanges(
  _ random: inout SeededGenerator, to changes: inout [TrackerChange], any: Bool
) {
  let dates = changes.compactMap { if case .addMeal(let meal) = $0 { meal.day } else { nil } }
  for _ in 0..<(any ? Int.random(in: 0...4, using: &random) : 0) {
    let own = dates.randomElement(using: &random)
    let date = own ?? randomDay(&random)
    let change: TrackerChange =
      switch Int.random(in: 0..<5, using: &random) {
      case 0: .closeDays(before: randomDay(&random))
      case 1: .noteTarget(date)
      default: .logDay(date)
      }
    changes.insert(change, at: Int.random(in: 0...changes.count, using: &random))
  }
}

/// Often the goal weight or part of the way there, so that quarters are passed.
private func randomWeighIn(_ random: inout SeededGenerator, on goal: Goal) -> WeighIn {
  var weight = randomPickedWeight(&random)
  if let plan = goal.activePlan, Bool.random(using: &random) {
    let way = Double.random(in: 0...1, using: &random)
    let start = plan.start.kilograms
    weight = Weight(kilograms: start + (plan.goal.kilograms - start) * way)!
  }
  // Few instants, so that some weigh-ins share one.
  let at = Date(timeIntervalSince1970: Double(Int.random(in: 0...50, using: &random)) * 1000.1)
  return WeighIn(weight: weight, at: at, day: randomDay(&random))
}

/// A new goal, a new target for the open one, or a weigh-in that may end it.
private func randomGoalEvent(_ random: inout SeededGenerator, on goal: Goal) -> Goal.Event {
  if case .active(let plan, _) = goal {
    let target = Energy(calories: .random(in: Rules.lowestTarget.calories...5000, using: &random))!
    switch Int.random(in: 0..<4, using: &random) {
    case 0: return .weighIn(plan.goal)
    case 1: return .weighIn(randomPickedWeight(&random))
    case 2:
      if let same = try? GoalPlan.planned(
        profile: randomPickedProfile(&random), goal: plan.goal, target: target, over: plan)
      {
        return .save(same)
      }
    default: break
    }
  }
  while true {
    switch randomGoal(&random) {
    case .active(let plan, _), .reached(let plan), .replaced(let plan): return .save(plan)
    case .notSet: continue
    }
  }
}

/// Meals to add, and ones already there, or just added, to change and delete. With them, what
/// the store then holds.
private func randomMealChanges(_ random: inout SeededGenerator, on saved: [Meal], any: Bool)
  throws -> (changes: [TrackerChange], after: [Meal])
{
  var changes: [TrackerChange] = []
  var after = saved
  for _ in 0..<(any ? Int.random(in: 0...6, using: &random) : 0) {
    let old = after.indices.randomElement(using: &random)
    switch (Int.random(in: 0..<4, using: &random), old) {
    case (0, let old?):
      let new = try randomMeal(&random, id: after[old].id)
      changes.append(.changeMeal(new))
      after[old] = new
    case (1, let old?):
      changes.append(.deleteMeal(after.remove(at: old).id))
    default:
      let new = try randomMeal(&random)
      changes.append(.addMeal(new))
      after.append(new)
    }
  }
  return (changes, after)
}

/// Puts in one change that cannot be made at that point: a meal added twice, or a change or
/// delete of one that is not there, which may have been deleted earlier in the set.
private func addBadChange(
  _ random: inout SeededGenerator, to changes: inout [TrackerChange], on saved: [Meal]
) throws -> StoreError {
  let at = Int.random(in: 0...changes.count, using: &random)
  var present = saved
  var gone: [UUID] = []
  for change in changes.prefix(at) {
    switch change {
    case .addMeal(let meal): present.append(meal)
    case .deleteMeal(let id):
      present.removeAll { $0.id == id }
      gone.append(id)
    default: break
    }
  }
  if Bool.random(using: &random), let again = present.randomElement(using: &random) {
    changes.insert(.addMeal(again), at: at)
    return .alreadySaved
  }
  let missing = try randomMeal(&random, id: gone.randomElement(using: &random))
  let change = TrackerChange.changeMeal(missing)
  changes.insert(Bool.random(using: &random) ? change : .deleteMeal(missing.id), at: at)
  return .notFound
}

private func randomMeal(_ random: inout SeededGenerator, id: UUID? = nil) throws -> Meal {
  let names = ["Toast", "Crème brûlée", "Cre\u{300}me", "寿司", "👩‍🍳 special", "O'Brien; --"]
  let day = randomDay(&random)
  let energy = Energy(
    kilojoules: .random(in: 0...Energy.mostPerMeal.kilojoules, using: &random))
  // Few instants, so that some meals share one.
  let loggedAt = Date(
    timeIntervalSince1970: Double(Int.random(in: 0...50, using: &random)) * 1000.1)
  return try Meal(
    id: id ?? randomID(&random), name: names.randomElement(using: &random) ?? "Toast",
    energy: energy!, day: day, loggedAt: loggedAt, type: .usual(at: loggedAt, in: .current))
}

private func randomID(_ random: inout SeededGenerator) -> UUID {
  let (first, second) = (random.next(), random.next())
  return withUnsafeBytes(of: (first, second)) { UUID(uuid: $0.load(as: uuid_t.self)) }
}
