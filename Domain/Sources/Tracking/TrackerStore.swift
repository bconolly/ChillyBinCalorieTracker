import Foundation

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

  /// The unit energy is shown in. `.calories` when none is saved.
  public let unit: Result<EnergyUnit, StoreError>

  /// How far Sprig has grown. A failure means it cannot be told, never that there is none.
  public let growth: Result<Growth, StoreError>

  /// Every weigh-in, oldest first.
  public let weighIns: Result<[WeighIn], StoreError>

  /// An entry for each saved meal that cannot be read: its date, or nil when that cannot be
  /// told. The rows are left where they are.
  public let unreadableMeals: [LocalDay?]

  /// The latest used first.
  public let savedMeals: Result<[SavedMeal], StoreError>
  public let unreadableSavedMeals: Int

  public init(
    meals: [Meal] = [], profile: Result<SavedProfile?, StoreError> = .success(nil),
    goal: Result<Goal, StoreError> = .success(.notSet),
    unit: Result<EnergyUnit, StoreError> = .success(.calories),
    growth: Result<Growth, StoreError> = .success(Growth()),
    weighIns: Result<[WeighIn], StoreError> = .success([]), unreadableMeals: [LocalDay?] = [],
    savedMeals: Result<[SavedMeal], StoreError> = .success([]), unreadableSavedMeals: Int = 0
  ) {
    self.unreadableSavedMeals = unreadableSavedMeals
    // The id settles those used in the same instant, as for meals.
    self.savedMeals = savedMeals.map {
      $0.sorted { ($1.lastUsed, $0.id.uuidString) < ($0.lastUsed, $1.id.uuidString) }
    }
    self.profile = profile
    self.goal = goal
    self.unit = unit
    self.growth = growth
    // The weight and day settle ones of the same instant, so that every store gives one order.
    self.weighIns = weighIns.map {
      $0.sorted {
        ($0.at, $0.weight.kilograms, DayRecord.key(of: $0.day))
          < ($1.at, $1.weight.kilograms, DayRecord.key(of: $1.day))
      }
    }
    self.unreadableMeals = unreadableMeals.sorted {
      ($0.map(DayRecord.key) ?? 0) < ($1.map(DayRecord.key) ?? 0)
    }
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
  public let unit: EnergyUnit
  public let growth: Result<Growth, StoreError>
  /// Saved meals that cannot be read, on any day.
  public let unreadableMeals: Int
  /// Whether one of those may be of this day, so that its total may be short.
  public let isMissingMeals: Bool
  /// Nil when no goal is being worked on, which includes one that has been reached.
  public let dailyEnergy: Result<Energy?, StoreError>

  /// What a new meal's type is filled in around.
  public var loggedTypes: Set<MealType> {
    Set(meals.map(\.type))
  }

  private var target: Energy? {
    (try? dailyEnergy.get()) ?? nil
  }

  /// Only when it is known that there is none.
  public var needsDailyEnergy: Bool {
    dailyEnergy == .success(nil)
  }

  /// What follows the total, for example "of 2,000 Cal".
  public var totalTail: String {
    target.map { "of \($0.text(in: unit))" } ?? unit.symbol
  }

  /// What goes before the total, so that one missing meals does not look complete.
  public var totalLead: String {
    isMissingMeals ? "At least " : ""
  }

  /// The total and what it is against, with the unit in words.
  public var spokenTotal: String {
    let lead = totalLead.lowercased()
    guard let target else { return lead + total.spoken(in: unit) }
    return "\(lead)\(total.figureText(in: unit)) of \(target.spoken(in: unit))"
  }

  /// What could not be read, to be said on Today.
  public var notes: [String] {
    notes(ofMeals: unreadableMeals > 0)
  }

  /// The same for another day, which speaks of meals that cannot be read only where one may be of
  /// it.
  public var notesForAnotherDay: [String] {
    notes(ofMeals: isMissingMeals)
  }

  private func notes(ofMeals: Bool) -> [String] {
    var notes: [String] = []
    if ofMeals {
      notes.append(TrackerData.unreadableMealsNote(unreadableMeals))
    }
    if case .failure = growth {
      notes.append("Sprig isn't growing for now. Nothing has been deleted.")
    }
    return notes
  }

  /// How full the bar is, from 0 to 1. It stops at full, as going over is not marked. Nil when
  /// there is nothing to measure against, or the total may be short.
  public var progress: Double? {
    if isMissingMeals { return nil }
    return target.map { min(Double(total.kilojoules) / Double($0.kilojoules), 1) }
  }

  public var hasMore: Bool {
    meals.count > Rules.mealsFirstShown
  }

  /// The newest are shown first, so that a meal just logged is seen.
  public func shownMeals(all: Bool) -> [Meal] {
    all ? meals : Array(meals.suffix(Rules.mealsFirstShown))
  }
}

extension TrackerData {
  /// What is said of things that cannot be read, given how many of what.
  static func unreadableNote(_ counted: String) -> String {
    "\(counted) can't be read. Nothing has been deleted."
  }

  static func unreadableMealsNote(_ count: Int) -> String {
    unreadableNote("\(count) saved \(count == 1 ? "meal" : "meals")")
  }

  public var savedMealList: SavedMealList {
    let all = try? savedMeals.get()
    return SavedMealList(
      all: all ?? [], unreadable: unreadableSavedMeals, isUnreadable: all == nil)
  }

  /// The unit to show energy in. One that cannot be read does not stop anything being shown.
  public var shownUnit: EnergyUnit {
    (try? unit.get()) ?? .calories
  }

  func isMissingMeals(on day: LocalDay) -> Bool {
    unreadableMeals.contains { $0 == nil || $0 == day }
  }

  /// The target now in force. Nil when no goal is being worked on.
  var dailyEnergy: Result<Energy?, StoreError> {
    goal.map { $0.activePlan?.target }
  }

  public func summary(on day: LocalDay) -> DaySummary {
    summary(on: day, of: meals.filter { $0.day == day }, dailyEnergy: dailyEnergy)
  }

  /// The same from the meals already picked out for the day, so that many days need no search
  /// each.
  func summary(
    on day: LocalDay, of meals: [Meal], dailyEnergy: Result<Energy?, StoreError>
  ) -> DaySummary {
    DaySummary(
      day: day, meals: meals, total: meals.total(on: day), unit: shownUnit, growth: growth,
      unreadableMeals: unreadableMeals.count, isMissingMeals: isMissingMeals(on: day),
      dailyEnergy: dailyEnergy)
  }
}

/// One thing to save.
public enum TrackerChange: Hashable, Sendable {
  /// Refused if a meal with its id is already saved, so that nothing is written over.
  case addMeal(Meal)
  /// Takes the place of the saved meal with its id. Refused if there is none, so that a deleted
  /// meal is not brought back, or as unreadable if that one cannot be read.
  case changeMeal(Meal)
  /// Refused like `changeMeal`.
  case deleteMeal(UUID)
  /// Takes the place of the saved details. Refused as unreadable if those there cannot be read,
  /// so that they are not written over.
  case saveProfile(SavedProfile)
  /// Takes the place of the saved details even if they cannot be read, so it is only for when
  /// the person has been told that and has entered them again.
  case replaceProfile(SavedProfile)
  /// Writes a move of the open goal, closing it when another takes over. Refused as unreadable
  /// if the saved goals cannot be read, so that they are not written over.
  case saveGoal(Goal.Change)
  /// Keeps the weigh-in, makes it the weight in the saved details, moves the open goal on and
  /// earns its milestones. The move is worked out from what is held when it is saved, so that no
  /// quarter counts twice. Refused as `notFound` with no details saved, and as unreadable if the
  /// details or the goals cannot be read.
  case recordWeight(WeighIn)
  /// Takes the place of the saved unit, even one that cannot be read, as a display preference
  /// holds nothing to keep.
  case saveUnit(EnergyUnit)
  /// Sets the "Require Face ID" switch, taking the place of one that cannot be read. It is for
  /// after the phone has checked its owner.
  case saveRequiresUnlock(Bool)
  /// A meal is about to be added to this date. It goes before the meal, so that a date that holds
  /// one already is told apart from an empty one.
  case logDay(LocalDay)
  /// Keeps the target now in force with this date's record, if it has one.
  case noteTarget(LocalDay)
  /// Settles what every date before this one has earned.
  case closeDays(before: LocalDay)
  /// Refused as `alreadySaved` if a saved meal with its id or the same foods is kept, and as
  /// `tooManySavedMeals` if as many are kept as can be, unreadable ones counted.
  case keepSavedMeal(SavedMeal)
  /// Takes the place of the saved meal with its id, to rename it. Refused like `changeMeal`.
  case changeSavedMeal(SavedMeal)
  /// Refused like `changeSavedMeal`. No meal logged from it changes.
  case removeSavedMeal(UUID)
  /// Moves when a saved meal was last used, and nothing else of it. Refused like
  /// `changeSavedMeal`.
  case useSavedMeal(UUID, at: Date)

  /// Whether `DayLedger.after` may move growth or a day for it.
  public var movesGrowth: Bool {
    switch self {
    case .recordWeight, .logDay, .noteTarget, .closeDays: true
    default: false
    }
  }
}

/// Why the store failed. It carries nothing else, so that showing or logging it gives nothing away.
public enum StoreError: Error, Equatable {
  case cannotOpen, cannotRead, cannotSave
  /// Something saved no longer passes the checks. It is left where it is.
  case unreadableData
  case alreadySaved
  case notFound
  case tooManySavedMeals
}

public protocol TrackerStore: Sendable {
  func read() async throws(StoreError) -> TrackerData

  /// The "Require Face ID" switch, off when none is saved. It is read on its own, so that nothing
  /// else is read while locked and nothing else that cannot be read gets in its way. Throws
  /// `unreadableData` when one is saved that cannot be read, so that it is not taken for off.
  func requiresUnlock() async throws(StoreError) -> Bool

  /// Saves every change or, when it throws, none of them.
  /// Growth is moved by `DayLedger.after`. Where it cannot be read it is left as it is, and
  /// everything else is still saved.
  func commit(_ changes: [TrackerChange]) async throws(StoreError)
}

extension TrackerStore {
  /// Saving a meal that is already saved is not a failure, so that a repeated tap adds nothing.
  /// `changes` are made with it, and are not made where it is saved already.
  public func save(_ meal: Meal, also changes: [TrackerChange] = []) async throws(StoreError) {
    try await commit([.logDay(meal.day), .addMeal(meal)] + changes, done: .alreadySaved)
  }

  /// A meal added to an earlier date. Every date before `today` is closed first and this one is
  /// not marked as logged, so that the meal earns nothing. One whose date is `today` by now is
  /// saved as any meal. Saving it again adds nothing. One dated after `today`, as after the clock
  /// has gone back, is refused as `cannotSave`, as it could earn when its date came. `changes`
  /// are as in `save`.
  public func save(missed meal: Meal, today: LocalDay, also changes: [TrackerChange] = [])
    async throws(StoreError)
  {
    guard meal.day != today else { return try await save(meal, also: changes) }
    guard meal.day < today else { throw .cannotSave }
    try await commit([.closeDays(before: today), .addMeal(meal)] + changes, done: .alreadySaved)
  }

  /// One that is gone stays gone, and that is not a failure.
  public func remove(_ saved: SavedMeal) async throws(StoreError) {
    try await commit([.removeSavedMeal(saved.id)], done: .notFound)
  }

  /// A meal that is gone stays gone, and that is not a failure. Given `today`, the dates before
  /// it are closed first where the meal is of one of them, so that the change earns nothing.
  public func change(_ meal: Meal, today: LocalDay? = nil) async throws(StoreError) {
    let changes = Self.closing(before: today, for: meal) + [.changeMeal(meal)]
    try await commit(changes, done: .notFound)
  }

  /// Deleting what is already deleted is not a failure. `today` is as in `change`.
  public func delete(_ meal: Meal, today: LocalDay? = nil) async throws(StoreError) {
    let changes = Self.closing(before: today, for: meal) + [.deleteMeal(meal.id)]
    try await commit(changes, done: .notFound)
  }

  private static func closing(before today: LocalDay?, for meal: Meal) -> [TrackerChange] {
    guard let today, meal.day < today else { return [] }
    return [.closeDays(before: today)]
  }

  /// `done` is the refusal that means there is nothing left to do.
  private func commit(_ changes: [TrackerChange], done: StoreError) async throws(StoreError) {
    do {
      try await commit(changes)
    } catch {
      guard error == done else { throw error }
    }
  }
}
