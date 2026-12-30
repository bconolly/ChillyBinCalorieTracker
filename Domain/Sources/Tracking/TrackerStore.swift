/// Everything kept on the phone, as it was last saved.
public struct TrackerData: Hashable, Sendable {
  /// Oldest first.
  public let meals: [Meal]
  /// Nil until details are saved. Kept apart from the meals, so that details that cannot be read
  /// do not hide them.
  public let profile: Result<SavedProfile?, StoreError>

  /// The goal being worked on, or `.notSet` when there is none. Ended goals are kept by the
  /// store and not read back here.
  public let goal: Result<Goal, StoreError>

  public init(
    meals: [Meal] = [], profile: Result<SavedProfile?, StoreError> = .success(nil),
    goal: Result<Goal, StoreError> = .success(.notSet)
  ) {
    self.profile = profile
    self.goal = goal
    // The id settles meals logged in the same instant, so that every store gives the same order.
    self.meals = meals.sorted {
      ($0.loggedAt, $0.id.uuidString) < ($1.loggedAt, $1.id.uuidString)
    }
  }
}

/// What Today shows for one day.
public struct DaySummary: Hashable, Sendable {
  public let day: LocalDay
  /// Oldest first.
  public let meals: [Meal]
  public let total: Energy
}

extension TrackerData {
  public func summary(on day: LocalDay) -> DaySummary {
    DaySummary(day: day, meals: meals.filter { $0.day == day }, total: meals.total(on: day))
  }
}

/// One thing to save.
public enum TrackerChange: Hashable, Sendable {
  /// Refused if a meal with its id is already saved, so that nothing is written over.
  case addMeal(Meal)
  /// Takes the place of the saved details. Refused as unreadable if those there cannot be read,
  /// so that they are not written over.
  case saveProfile(SavedProfile)
  /// Writes a move of the open goal, closing it when another takes over. Refused as unreadable
  /// if the saved goals cannot be read, so that they are not written over.
  case saveGoal(Goal.Change)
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

extension TrackerStore {
  /// Saving a meal that is already saved is not a failure, so that a repeated tap adds nothing.
  public func save(_ meal: Meal) async throws(StoreError) {
    do {
      try await commit([.addMeal(meal)])
    } catch {
      guard error == .alreadySaved else { throw error }
    }
  }
}
