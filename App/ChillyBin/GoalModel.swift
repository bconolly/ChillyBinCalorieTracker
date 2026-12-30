import Observation
import Tracking

/// What the Goal tab watches. The rules are in `TodayLog`.
@MainActor @Observable final class GoalModel {
  enum State: Equatable {
    case loading, failed
    case ready(SavedProfile?)
  }

  private(set) var state = State.loading
  private let log: TodayLog

  init(log: TodayLog) {
    self.log = log
  }

  /// A failure leaves everything saved where it is.
  func refresh() async {
    do {
      state = .ready(try await log.profile())
    } catch {
      state = .failed
    }
  }

  func save(_ profile: Profile) async throws(StoreError) {
    try await log.save(profile)
    await refresh()
  }

  func save(_ plan: GoalPlan) async throws(StoreError) {
    try await log.save(plan)
    await refresh()
  }
}
