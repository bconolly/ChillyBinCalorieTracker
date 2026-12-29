/// Everything kept on the phone, as it was last saved.
public struct TrackerData: Hashable, Sendable {
  /// Oldest first.
  public let meals: [Meal]

  public init(meals: [Meal] = []) {
    // The id settles meals logged in the same instant, so that every store gives the same order.
    self.meals = meals.sorted {
      ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString)
    }
  }
}

/// One thing to save.
public enum TrackerChange: Hashable, Sendable {
  /// Refused if a meal with its id is already saved, so that nothing is written over.
  case addMeal(Meal)
}

/// Why the store failed. It carries nothing else, so that showing or logging it gives nothing away.
public enum StoreError: Error, Equatable {
  case cannotOpen, cannotRead, cannotSave
  /// Something saved no longer passes the checks. It is left where it is.
  case unreadableData
  case alreadySaved
}

public protocol TrackerStore: Sendable {
  func read() async throws(StoreError) -> TrackerData

  /// Saves every change or, when it throws, none of them.
  func commit(_ changes: [TrackerChange]) async throws(StoreError)
}
