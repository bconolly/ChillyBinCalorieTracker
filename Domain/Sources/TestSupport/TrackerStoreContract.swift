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
  var saved: [Meal] = []
  var details: SavedProfile?
  var goal = Goal.notSet
  var unit = EnergyUnit.calories
  func holding() -> TrackerData {
    TrackerData(
      meals: saved, profile: .success(details), goal: .success(goal), unit: .success(unit))
  }
  for index in 0...sets {
    // The first pass saves nothing, to see that an empty store reads as empty.
    var meals: [Meal] = []
    for _ in 0..<(index == 0 ? 0 : Int.random(in: 0...4, using: &random)) {
      meals.append(try randomMeal(&random))
    }
    var changes = meals.map(TrackerChange.addMeal)
    // Some sets give new details, now and then twice, when the later ones are kept.
    var given: SavedProfile?
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      let new = SavedProfile(profile: randomProfile(&random), weighedOn: randomDay(&random))
      changes.append(.saveProfile(new))
      given = new
    }
    // Some sets move the goal on, now and then more than once.
    var moved = goal
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      guard let change = moved.after(randomGoalEvent(&random, on: moved)) else { continue }
      changes.append(.saveGoal(change))
      moved = change.open
    }
    // Some sets change the unit, now and then more than once.
    var shown = unit
    for _ in 0..<(index == 0 ? 0 : [0, 0, 1, 2].randomElement(using: &random) ?? 0) {
      shown = EnergyUnit.allCases.randomElement(using: &random) ?? shown
      changes.append(.saveUnit(shown))
    }
    // Some sets have one bad change: a meal that is saved already, or twice in the set.
    let again =
      Int.random(in: 0..<4, using: &random) == 0
      ? (saved + meals).randomElement(using: &random) : nil
    if let again {
      changes.insert(.addMeal(again), at: Int.random(in: 0...changes.count, using: &random))
    }
    var refusal: StoreError?
    do { try await store.commit(changes) } catch { refusal = error }
    guard refusal == (again == nil ? nil : .alreadySaved) else {
      throw ContractBroken(what: "set \(index) gave \(String(describing: refusal))")
    }
    if again == nil {
      saved += meals
      details = given ?? details
      goal = moved
      unit = shown
    }
    guard try await store.read() == holding() else {
      throw ContractBroken(what: "after set \(index) the store does not hold what was saved")
    }
  }
  return holding()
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

private func randomMeal(_ random: inout SeededGenerator) throws -> Meal {
  let names = ["Toast", "Crème brûlée", "Cre\u{300}me", "寿司", "👩‍🍳 special", "O'Brien; --"]
  let day = randomDay(&random)
  let energy = Energy(
    kilojoules: .random(in: 0...Energy.mostPerMeal.kilojoules, using: &random))
  return try Meal(
    id: randomID(&random), name: names.randomElement(using: &random) ?? "Toast",
    energy: energy!, day: day,
    // Few instants, so that some meals share one.
    loggedAt: Date(timeIntervalSince1970: Double(Int.random(in: 0...50, using: &random)) * 1000.1))
}

private func randomID(_ random: inout SeededGenerator) -> UUID {
  let (first, second) = (random.next(), random.next())
  return withUnsafeBytes(of: (first, second)) { UUID(uuid: $0.load(as: uuid_t.self)) }
}
