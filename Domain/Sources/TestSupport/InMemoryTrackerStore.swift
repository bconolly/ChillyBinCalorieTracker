import Tracking

/// The `TrackerStore` for tests that need one but not the phone's.
public actor InMemoryTrackerStore: TrackerStore {
  private var meals: [Meal] = []

  public init() {}

  public func read() -> TrackerData {
    TrackerData(meals: meals)
  }

  public func commit(_ changes: [TrackerChange]) throws(StoreError) {
    var after = meals
    for change in changes {
      switch change {
      case .addMeal(let meal):
        guard !after.contains(where: { $0.id == meal.id }) else { throw .alreadySaved }
        after.append(meal)
      }
    }
    meals = after
  }
}
