/// Opens the store when first asked, and reads and saves what the screens show.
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

  /// Nil until "About you" has been saved.
  public func profile() async throws(StoreError) -> SavedProfile? {
    try await opened().read().profile.get()
  }

  /// The weight given is the weight today.
  public func save(_ profile: Profile) async throws(StoreError) {
    let saved = SavedProfile(profile: profile, weighedOn: clock.today)
    try await opened().commit([.saveProfile(saved)])
  }

  private func opened() throws(StoreError) -> any TrackerStore {
    if let store { return store }
    let new = try open()
    store = new
    return new
  }
}
