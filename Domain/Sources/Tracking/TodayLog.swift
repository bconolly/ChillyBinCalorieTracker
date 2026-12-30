/// Opens the store when first asked, and reads and saves what Today shows.
@MainActor public final class TodayLog {
  public let clock: any Clock
  private let open: @MainActor () throws(StoreError) -> any TrackerStore
  private var store: (any TrackerStore)?

  public init(
    clock: any Clock, open: @escaping @MainActor () throws(StoreError) -> any TrackerStore
  ) {
    self.clock = clock
    self.open = open
  }

  /// Today's date is taken on each read, so that the day moves on after midnight.
  public func today() async throws(StoreError) -> DaySummary {
    let data = try await opened().read()
    return data.summary(on: clock.today)
  }

  public func save(_ meal: Meal) async throws(StoreError) {
    try await opened().save(meal)
  }

  private func opened() throws(StoreError) -> any TrackerStore {
    if let store { return store }
    let new = try open()
    store = new
    return new
  }
}
