import Foundation
import Tracking

/// The `TrackerStore` for tests that need one but not the phone's.
public actor InMemoryTrackerStore: TrackerStore {
  private var meals: [Meal] = []
  private var profile: SavedProfile?
  private var goal = Goal.notSet
  private var unit = EnergyUnit.calories
  private var isLocking = false
  private var ledger = DayLedger()
  private var weighIns: [WeighIn] = []
  private var savedMeals: [SavedMeal] = []

  public init() {}

  public func read() -> TrackerData {
    TrackerData(
      meals: meals, profile: .success(profile), goal: .success(goal), unit: .success(unit),
      growth: .success(ledger.growth), weighIns: .success(weighIns),
      savedMeals: .success(savedMeals))
  }

  public func requiresUnlock() -> Bool { isLocking }

  public func commit(_ changes: [TrackerChange]) throws(StoreError) {
    var after = meals
    var details = profile
    var open = goal
    var shown = unit
    var locks = isLocking
    var weighed = weighIns
    var kept = savedMeals
    for change in changes {
      switch change {
      case .addMeal(let meal):
        guard !after.contains(where: { $0.id == meal.id }) else { throw .alreadySaved }
        after.append(meal)
      case .changeMeal(let meal):
        after[try Self.index(of: meal.id, in: after)] = meal
      case .deleteMeal(let id):
        after.remove(at: try Self.index(of: id, in: after))
      case .saveProfile(let new), .replaceProfile(let new):
        details = new
      case .saveGoal(let change):
        open = change.open
      case .recordWeight(let weighIn):
        guard let old = details else { throw .notFound }
        details = old.weighed(weighIn)
        open = open.after(.weighIn(weighIn.weight))?.open ?? open
        weighed.append(weighIn)
      case .saveUnit(let new):
        shown = new
      case .saveRequiresUnlock(let new):
        locks = new
      case .logDay, .noteTarget, .closeDays:
        break
      case .keepSavedMeal, .changeSavedMeal, .removeSavedMeal, .useSavedMeal:
        try Self.make(change, in: &kept)
      }
    }
    // Worked out from what was held before the set, which it walks through itself.
    ledger = ledger.after(changes, on: read())
    meals = after
    profile = details
    goal = open
    unit = shown
    isLocking = locks
    weighIns = weighed
    savedMeals = kept
  }

  private static func make(_ change: TrackerChange, in kept: inout [SavedMeal])
    throws(StoreError)
  {
    switch change {
    case .keepSavedMeal(let new):
      guard !kept.contains(where: { $0.id == new.id || $0.foods == new.foods }) else {
        throw .alreadySaved
      }
      guard kept.count < Rules.mostSavedMeals else { throw .tooManySavedMeals }
      kept.append(new)
    case .changeSavedMeal(let new):
      kept[try index(of: new.id, in: kept)] = new
    case .removeSavedMeal(let id):
      kept.remove(at: try index(of: id, in: kept))
    case .useSavedMeal(let id, let instant):
      let place = try index(of: id, in: kept)
      kept[place] = kept[place].used(at: instant)
    default: break
    }
  }

  private static func index<Item: Identifiable>(of id: Item.ID, in items: [Item])
    throws(StoreError) -> Int
  {
    guard let index = items.firstIndex(where: { $0.id == id }) else { throw .notFound }
    return index
  }
}
