import Observation
import Tracking

/// Opens the store when first asked, and holds what Today shows.
@MainActor @Observable final class TodayModel {
  enum State: Equatable {
    case loading, failed
    case ready(DaySummary)
  }

  private(set) var state = State.loading
  let clock: any Tracking.Clock
  private let open: @MainActor () throws(StoreError) -> any TrackerStore
  private var store: (any TrackerStore)?

  init(
    clock: any Tracking.Clock, open: @escaping @MainActor () throws(StoreError) -> any TrackerStore
  ) {
    self.clock = clock
    self.open = open
  }

  /// Reads again, and takes today's date again. A failure leaves everything saved where it is.
  func refresh() async {
    do {
      let data = try await opened().read()
      state = .ready(data.summary(on: clock.today))
    } catch {
      state = .failed
    }
  }

  func save(_ meal: Meal) async throws(StoreError) {
    try await opened().save(meal)
    await refresh()
  }

  private func opened() throws(StoreError) -> any TrackerStore {
    if let store { return store }
    let new = try open()
    store = new
    return new
  }
}
