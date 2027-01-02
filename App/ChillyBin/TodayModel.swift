import Foundation
import Observation
import Tracking

/// What the screens watch. The rules are in `TodayLog`.
@MainActor @Observable final class TodayModel {
  /// What a screen has of something it reads.
  enum Reading<Value> {
    case loading, failed
    case ready(Value)

    /// Nil is what could not be read.
    init(_ value: Value?) {
      self = value.map(Self.ready) ?? .failed
    }
  }

  typealias State = Reading<DaySummary>

  private(set) var state = State.loading
  /// Counts the reads of today. History and a day read again when it moves, as what they show may
  /// have changed too.
  private(set) var reads = 0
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
    state = State(try? await log.today())
    reads += 1
  }

  func history() async -> Reading<History> {
    Reading(try? await log.history())
  }

  func summary(on day: LocalDay) async -> Reading<DaySummary> {
    Reading(try? await log.summary(on: day))
  }

  /// Whether `day` is over, so that a meal added to it is a missed one.
  func isBeforeToday(_ day: LocalDay) -> Bool {
    day < clock.today
  }

  /// Nil when they cannot be read.
  func recentMeals() async -> [Meal]? {
    try? await log.recentMeals()
  }

  /// A missed meal is one of an earlier day, which earns nothing.
  func save(_ meal: Meal, isMissed: Bool) async throws(StoreError) {
    if isMissed {
      try await log.saveMissed(meal)
    } else {
      try await log.save(meal)
    }
    await refresh()
  }

  /// See `TodayLog.logAgain`.
  func logAgain(_ meal: Meal, as id: UUID) async throws {
    try await log.logAgain(meal, as: id)
    await refresh()
  }

  /// Nil when nothing can be read.
  func savedMeals() async -> SavedMealList? {
    try? await log.savedMeals()
  }

  /// See `TodayLog.keep`.
  func keep(_ meal: Meal, as name: String, id: UUID) async throws -> KeptMeal {
    try await log.keep(meal, as: name, id: id)
  }

  /// See `TodayLog.add`.
  func add(_ saved: SavedMeal, missedOn day: LocalDay?, as id: UUID) async throws {
    try await log.add(saved, missedOn: day, as: id)
    await refresh()
  }

  /// Reads again after, so that a list of saved meals does too.
  func rename(_ saved: SavedMeal, to name: String) async throws {
    try await log.rename(saved, to: name)
    await refresh()
  }

  func remove(_ saved: SavedMeal) async throws(StoreError) {
    try await log.remove(saved)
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

extension TodayModel.Reading: Equatable where Value: Equatable {}
