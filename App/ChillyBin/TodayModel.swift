import Observation
import Tracking

@MainActor @Observable final class TodayModel {
  enum State: Equatable {
    case loading, failed
    case ready(DaySummary)
  }

  private(set) var state = State.loading
  let clock: any Tracking.Clock

  init(
    clock: any Tracking.Clock, open: @escaping @MainActor () throws(StoreError) -> any TrackerStore
  ) {
    self.clock = clock
  }

  func refresh() async {}

  func save(_ meal: Meal) async throws(StoreError) {}
}
