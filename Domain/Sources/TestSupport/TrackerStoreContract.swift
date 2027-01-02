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
  try await checkKeepsFoodsAndType(store, &random)
  try await checkAMissedMealEarnsNothing(store, &random)
  try await checkKeepsNoMoreSavedMealsThanItCan(store, &random)
  var saved: [Meal] = []
  var details: SavedProfile?
  var goal = Goal.notSet
  var unit = EnergyUnit.calories
  var requiresUnlock = false
  var ledger = DayLedger()
  var weighIns: [WeighIn] = []
  var kept: [SavedMeal] = []
  func holding() -> TrackerData {
    TrackerData(
      meals: saved, profile: .success(details), goal: .success(goal), unit: .success(unit),
      growth: .success(ledger.growth), weighIns: .success(weighIns), savedMeals: .success(kept))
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
    let stillKept = try addSavedMealChanges(&random, to: &changes, on: kept, any: index > 0)
    addDayChanges(&random, to: &changes, any: index > 0)
    // Some sets have one change that the store must refuse, somewhere among the others.
    var expected: StoreError?
    if Int.random(in: 0..<4, using: &random) == 0 {
      expected = try addBadChange(&random, to: &changes, on: saved)
    } else if index > 0, Int.random(in: 0..<6, using: &random) == 0 {
      expected = try addBadSavedMealChange(&random, to: &changes, on: stillKept)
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
      kept = stillKept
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

/// A meal for a date that is over is saved once, and the date earns nothing by it or after it.
/// `store` starts empty and is left so, but for its record of that date, which no generated date
/// can be, as theirs stop at the 28th.
private func checkAMissedMealEarnsNothing(
  _ store: some TrackerStore, _ random: inout SeededGenerator
) async throws {
  let date = LocalDay(year: 2000, month: 6, day: 30)!
  let later = LocalDay(year: 2000, month: 7, day: 1)!
  let any = try randomMeal(&random)
  let (missed, after) = (try any.moved(to: date), try randomMeal(&random).moved(to: date))
  try await store.commit([.closeDays(before: later), .addMeal(missed)])
  var refusal: StoreError?
  do {
    try await store.commit([.closeDays(before: later), .addMeal(missed)])
  } catch { refusal = error }
  let held = try await store.read()
  guard refusal == .alreadySaved, held == TrackerData(meals: [missed]) else {
    throw ContractBroken(what: "a missed meal was not kept once with nothing earned")
  }
  // With it gone the date holds nothing, and a meal logged on it still earns nothing.
  try await store.commit([.deleteMeal(missed.id)])
  try await store.commit([.logDay(date), .addMeal(after)])
  try await store.commit([.closeDays(before: later)])
  guard try await store.read() == TrackerData(meals: [after]) else {
    throw ContractBroken(what: "the date of a missed meal earned something")
  }
  try await store.commit([.deleteMeal(after.id)])
}

/// `store` starts with no saved meals and is left so.
private func checkKeepsNoMoreSavedMealsThanItCan(
  _ store: some TrackerStore, _ random: inout SeededGenerator
) async throws {
  let full = try (0..<Rules.mostSavedMeals).map { _ in try randomSavedMeal(&random) }
  try await store.commit(full.map(TrackerChange.keepSavedMeal))
  let extra = try randomSavedMeal(&random)
  var refusal: StoreError?
  do {
    try await store.commit([.keepSavedMeal(extra)])
  } catch { refusal = error }
  let held = try await store.read()
  guard refusal == .tooManySavedMeals, held == TrackerData(savedMeals: .success(full)) else {
    throw ContractBroken(what: "one more saved meal than can be kept was not refused")
  }
  try await store.commit(full.map { .removeSavedMeal($0.id) })
}

/// Saved meals to keep, and ones already kept, or just kept, to rename, use and remove. Gives
/// what the store then holds.
private func addSavedMealChanges(
  _ random: inout SeededGenerator, to changes: inout [TrackerChange], on kept: [SavedMeal],
  any: Bool
) throws -> [SavedMeal] {
  var after = kept
  for _ in 0..<(any ? Int.random(in: 0...3, using: &random) : 0) {
    let old = after.indices.randomElement(using: &random)
    switch (Int.random(in: 0..<5, using: &random), old) {
    case (0, let old?):
      after[old] = try after[old].renamed(to: "Renamed \(Int.random(in: 0...9, using: &random))")
      changes.append(.changeSavedMeal(after[old]))
    case (1, let old?):
      changes.append(.removeSavedMeal(after.remove(at: old).id))
    case (2, let old?):
      let at = randomInstant(&random)
      after[old] = after[old].used(at: at)
      changes.append(.useSavedMeal(after[old].id, at: at))
    default:
      guard after.count < Rules.mostSavedMeals else { continue }
      let new = try randomSavedMeal(&random)
      changes.append(.keepSavedMeal(new))
      after.append(new)
    }
  }
  return after
}

/// Puts at the end one change of a saved meal that cannot be made: the same foods or id kept
/// twice, or a change of one that is not kept.
private func addBadSavedMealChange(
  _ random: inout SeededGenerator, to changes: inout [TrackerChange], on kept: [SavedMeal]
) throws -> StoreError {
  let missing = try randomSavedMeal(&random)
  if let held = kept.randomElement(using: &random), Bool.random(using: &random) {
    let sameFoods = try SavedMeal(name: "Again", foods: held.foods, lastUsed: held.lastUsed)
    let sameID = try SavedMeal(
      id: held.id, name: "Again", foods: missing.foods, lastUsed: held.lastUsed)
    changes.append(.keepSavedMeal(Bool.random(using: &random) ? sameFoods : sameID))
    return .alreadySaved
  }
  let bad: [TrackerChange] = [
    .changeSavedMeal(missing), .removeSavedMeal(missing.id),
    .useSavedMeal(missing.id, at: missing.lastUsed),
  ]
  changes.append(bad.randomElement(using: &random) ?? .removeSavedMeal(missing.id))
  return .notFound
}

/// Few instants, so that some share one.
private func randomInstant(_ random: inout SeededGenerator) -> Date {
  Date(timeIntervalSince1970: Double(Int.random(in: 0...50, using: &random)) * 1000.1)
}

private func randomSavedMeal(_ random: inout SeededGenerator) throws -> SavedMeal {
  let meal = try randomMeal(&random)
  return try SavedMeal(
    id: randomID(&random), name: "Saved", foods: meal.foods, lastUsed: randomInstant(&random))
}

/// The most and longest foods a meal can have, then other foods and another type in their place.
/// `store` starts empty and is left so.
private func checkKeepsFoodsAndType(
  _ store: some TrackerStore, _ random: inout SeededGenerator
) async throws {
  let longest = try randomMeal(&random, foods: longestFoods(), type: .snack)
  let changed = try randomMeal(
    &random, id: longest.id,
    foods: [
      MealFood(name: "Egg", amount: "2 × 1 egg, 100 g", energy: Energy(kilojoules: 600)!),
      MealFood(name: "Toast", energy: .zero),
    ], type: .dinner)
  for (change, meal) in [
    (TrackerChange.addMeal(longest), longest), (.changeMeal(changed), changed),
  ] {
    try await store.commit([change])
    guard try await store.read().meals == [meal] else {
      throw ContractBroken(what: "a meal of \(meal.foods.count) foods did not come back")
    }
  }
  try await store.commit([.deleteMeal(changed.id)])
  let saved = try SavedMeal(
    name: String(repeating: "é", count: Rules.longestSavedMealName), foods: longest.foods,
    lastUsed: longest.loggedAt)
  try await store.commit([.keepSavedMeal(saved)])
  guard try await store.read().savedMeals == .success([saved]) else {
    throw ContractBroken(what: "a saved meal as large as one can be did not come back")
  }
  try await store.commit([.removeSavedMeal(saved.id)])
}

/// As many foods as a meal takes, each with a name and amount as long as one can be.
public func longestFoods() throws -> [MealFood] {
  // Four code points of four bytes to a character, the most there can be of each.
  let marks = "\u{1D165}\u{1D166}\u{1D167}"
  let character = "\u{1D41E}" + marks
  let energy = Energy(
    kilojoules: Energy.mostPerMeal.kilojoules / Rules.foodsInAMeal.upperBound)!
  return try (1...Rules.foodsInAMeal.upperBound).map { number in
    // Tells the foods apart, so that their order shows.
    let mark = String(number).map { "\($0)" + marks }.joined()
    return try MealFood(
      name: mark + String(repeating: character, count: Meal.longestName - String(number).count),
      amount: String(repeating: character, count: Rules.longestAmount), energy: energy)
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

/// A meal of a few foods, with a type chosen apart from its time, unless they are given.
private func randomMeal(
  _ random: inout SeededGenerator, id: UUID? = nil, foods: [MealFood]? = nil,
  type: MealType? = nil
) throws -> Meal {
  let names = ["Toast", "Crème brûlée", "Cre\u{300}me", "寿司", "👩‍🍳 special", "O'Brien; --"]
  let day = randomDay(&random)
  let loggedAt = randomInstant(&random)
  let most = Energy.mostPerMeal.kilojoules / 4
  let own = try (0..<Int.random(in: 1...4, using: &random)).map { _ in
    try MealFood(
      name: names.randomElement(using: &random) ?? "Toast",
      amount: (names + [""]).randomElement(using: &random) ?? "",
      energy: Energy(kilojoules: .random(in: 0...most, using: &random))!)
  }
  let chosen = MealType.allCases.randomElement(using: &random) ?? .snack
  return try Meal(
    id: id ?? randomID(&random), type: type ?? chosen, foods: foods ?? own, day: day,
    loggedAt: loggedAt)
}

extension Meal {
  fileprivate func moved(to day: LocalDay) throws -> Meal {
    try Meal(id: id, type: type, foods: foods, day: day, loggedAt: loggedAt)
  }
}

private func randomID(_ random: inout SeededGenerator) -> UUID {
  let (first, second) = (random.next(), random.next())
  return withUnsafeBytes(of: (first, second)) { UUID(uuid: $0.load(as: uuid_t.self)) }
}
