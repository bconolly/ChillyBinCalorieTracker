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

  public init() {}

  public func read() -> TrackerData {
    TrackerData(
      meals: meals, profile: .success(profile), goal: .success(goal), unit: .success(unit),
      growth: .success(ledger.growth))
  }

  public func requiresUnlock() -> Bool { isLocking }

  public func commit(_ changes: [TrackerChange]) throws(StoreError) {
    var after = meals
    var details = profile
    var open = goal
    var shown = unit
    var locks = isLocking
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
      case .saveUnit(let new):
        shown = new
      case .saveRequiresUnlock(let new):
        locks = new
      case .logDay, .noteTarget, .closeDays:
        break
      }
    }
    // Worked out from what was held before the set, which it walks through itself.
    ledger = ledger.after(changes, on: read())
    meals = after
    profile = details
    goal = open
    unit = shown
    isLocking = locks
  }

  private static func index(of id: UUID, in meals: [Meal]) throws(StoreError) -> Int {
    guard let index = meals.firstIndex(where: { $0.id == id }) else { throw .notFound }
    return index
  }
}
