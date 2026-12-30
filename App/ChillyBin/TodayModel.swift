import Observation
import Tracking

/// What the screens watch. The rules are in `TodayLog`.
@MainActor @Observable final class TodayModel {
  enum State: Equatable {
    case loading, failed
    case ready(DaySummary)
  }

  private(set) var state = State.loading
  private let log: TodayLog
  var clock: any Tracking.Clock { log.clock }
  var unit: EnergyUnit {
    if case .ready(let day) = state { day.unit } else { .calories }
  }

  /// What a new meal's type is filled in around. None when what is shown is not today's.
  var loggedTypes: Set<MealType> {
    if case .ready(let day) = state, day.day == clock.today { day.loggedTypes } else { [] }
  }

  init(log: TodayLog) {
    self.log = log
  }

  /// A failure leaves everything saved where it is.
  func refresh() async {
    do {
      state = .ready(try await log.today())
    } catch {
      state = .failed
    }
  }

  /// Nil when they cannot be read.
  func recentMeals() async -> [Meal]? {
    try? await log.recentMeals()
  }

  func save(_ meal: Meal) async throws(StoreError) {
    try await log.save(meal)
    await refresh()
  }

  func change(_ meal: Meal, to new: Meal) async throws(StoreError) {
    try await log.change(meal, to: new)
    await refresh()
  }

  func delete(_ meal: Meal) async throws(StoreError) {
    try await log.delete(meal)
    await refresh()
  }
}
