import Tracking

/// The `TrackerStore` for tests that need one but not the phone's.
public actor InMemoryTrackerStore: TrackerStore {
  private var meals: [Meal] = []
  private var profile: SavedProfile?
  private var goal = Goal.notSet
  private var unit = EnergyUnit.calories

  public init() {}

  public func read() -> TrackerData {
    TrackerData(
      meals: meals, profile: .success(profile), goal: .success(goal), unit: .success(unit))
  }

  public func commit(_ changes: [TrackerChange]) throws(StoreError) {
    var after = meals
    var details = profile
    var open = goal
    var shown = unit
    for change in changes {
      switch change {
      case .addMeal(let meal):
        guard !after.contains(where: { $0.id == meal.id }) else { throw .alreadySaved }
        after.append(meal)
      case .saveProfile(let new):
        details = new
      case .saveGoal(let change):
        open = change.open
      case .saveUnit(let new):
        shown = new
      }
    }
    meals = after
    profile = details
    goal = open
    unit = shown
  }
}
