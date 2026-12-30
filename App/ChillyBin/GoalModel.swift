import Observation
import Tracking

/// What the Goal tab watches. The rules are in `TodayLog` and `GoalDraft`.
@MainActor @Observable final class GoalModel {
  enum State: Equatable {
    case loading, failed
    case unreadableDetails(hasGoal: Bool)
    case ready(GoalDetails?)
  }

  private(set) var state = State.loading
  private(set) var unit = EnergyUnit.calories
  private let log: TodayLog

  init(log: TodayLog) {
    self.log = log
  }

  /// A failure leaves everything saved where it is.
  func refresh() async {
    // A unit that cannot be read does not stop the details being shown.
    unit = (try? await log.unit()) ?? .calories
    do {
      state = .ready(try await log.details())
    } catch {
      if let hasGoal = await log.goalBesideUnreadableDetails() {
        state = .unreadableDetails(hasGoal: hasGoal)
      } else {
        state = .failed
      }
    }
  }

  func save(_ profile: Profile) async throws(StoreError) {
    // The form is only reached from there once the person has been told.
    if case .unreadableDetails = state {
      try await log.replaceDetails(profile)
    } else {
      try await log.save(profile)
    }
    await refresh()
  }

  func save(_ unit: EnergyUnit) async throws(StoreError) {
    try await log.save(unit)
    await refresh()
  }

  func save(_ plan: GoalPlan) async throws(StoreError) {
    try await log.save(plan)
    await refresh()
  }
}
