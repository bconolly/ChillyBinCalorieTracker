import Foundation

/// What the Goal tab shows once details are saved.
public struct GoalDetails: Hashable, Sendable {
  public let saved: SavedProfile
  /// Nil until a goal is saved.
  public let plan: GoalPlan?
  /// What to draw Sprig as.
  public let growth: Growth

  public init(saved: SavedProfile, plan: GoalPlan?, growth: Growth) {
    self.saved = saved
    self.plan = plan
    self.growth = growth
  }
}

extension TrackerData {
  /// Nil until "About you" has been saved.
  fileprivate func details() throws(StoreError) -> GoalDetails? {
    guard let saved = try profile.get() else { return nil }
    return GoalDetails(saved: saved, plan: try goal.get().activePlan, growth: growth.drawn)
  }

  /// The saved meal that a new one of these would repeat.
  fileprivate func kept(_ id: UUID, or foods: [MealFood]) throws(StoreError) -> SavedMeal? {
    try savedMeals.get().first { $0.id == id } ?? savedMealList.keeping(foods)
  }

  /// When a saved meal used at `now` is held to have been used: after every other, so that it is
  /// first even with the clock set back.
  fileprivate func lastUsed(at now: Date, of id: UUID) -> Date {
    guard let newest = savedMealList.all.first(where: { $0.id != id }) else { return now }
    return max(now, newest.lastUsed + 1)
  }

  /// A saved meal as it is kept now.
  fileprivate func held(_ saved: SavedMeal) throws(StoreError) -> SavedMeal {
    guard let held = try savedMeals.get().first(where: { $0.id == saved.id }) else {
      throw .notFound
    }
    return held
  }
}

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
    let store = try opened()
    // A day that is over is settled on the first read after it. One that cannot be is left for a
    // later read, so that nothing stops what is saved being shown.
    try? await store.commit([.closeDays(before: clock.today)])
    let data = try await store.read()
    return data.summary(on: clock.today)
  }

  /// A day as it is shown, which is against the target now in force.
  public func summary(on day: LocalDay) async throws(StoreError) -> DaySummary {
    try await read().summary(on: day)
  }

  /// See `TrackerData.history`.
  public func history() async throws(StoreError) -> History {
    try await read().history(on: clock.today)
  }

  /// Saves the foods of `meal` as a new meal of today, with its type filled in as any new meal's
  /// is. Given the same `id` again, as for a repeated tap, it adds nothing more. Throws a
  /// `Meal.FoodsRefusal` for foods that could not be entered now, or a `StoreError`.
  @discardableResult
  public func logAgain(_ meal: Meal, as id: UUID = UUID()) async throws -> Meal {
    let data = try await read()
    if let done = data.meals.first(where: { $0.id == id }) { return done }
    return try await log(meal.foods, as: id, at: clock.now, over: data)
  }

  /// See `TrackerData.savedMealList`.
  public func savedMeals() async throws(StoreError) -> SavedMealList {
    try await read().savedMealList
  }

  /// Keeps the foods of `meal` under a name, and logs nothing. Foods that are kept already are
  /// not kept again. Throws a `SavedMeal.Refusal` or a `StoreError`.
  public func keep(_ meal: Meal, as name: String, id: UUID = UUID()) async throws -> KeptMeal {
    let data = try await read()
    if let old = try data.kept(id, or: meal.foods) { return .alreadyKept(old) }
    let new = try SavedMeal(
      id: id, name: name, foods: meal.foods, lastUsed: data.lastUsed(at: clock.now, of: id))
    do {
      try await opened().commit([.keepSavedMeal(new)])
    } catch .tooManySavedMeals {
      throw SavedMeal.Refusal.full
    } catch {
      // Another tap may have kept it first.
      guard error == .alreadySaved, let old = try await read().kept(id, or: meal.foods) else {
        throw error
      }
      return .alreadyKept(old)
    }
    return .added(new)
  }

  /// Throws a `SavedMeal.Refusal` for the name, or a `StoreError`.
  public func rename(_ saved: SavedMeal, to name: String) async throws {
    let held = try await read().held(saved)
    try await opened().commit([.changeSavedMeal(held.renamed(to: name))])
  }

  /// One that is gone already is done. No logged meal changes.
  public func remove(_ saved: SavedMeal) async throws(StoreError) {
    _ = try await read().savedMeals.get()
    try await opened().remove(saved)
  }

  /// Logs a saved meal's foods as `logAgain` does, and notes that it was used. Given `day`, an
  /// earlier one, it is a missed meal of that day, which earns nothing.
  @discardableResult
  public func add(_ saved: SavedMeal, missedOn day: LocalDay? = nil, as id: UUID = UUID())
    async throws -> Meal
  {
    let data = try await read()
    if let done = data.meals.first(where: { $0.id == id }) { return done }
    let held = try data.held(saved)
    let now = clock.now
    let use = TrackerChange.useSavedMeal(held.id, at: data.lastUsed(at: now, of: held.id))
    return try await log(held.foods, as: id, on: day, at: now, over: data, also: [use])
  }

  /// `now` is read once, so that the type, the time and the day agree.
  private func log(
    _ foods: [MealFood], as id: UUID, on chosen: LocalDay? = nil, at now: Date,
    over data: TrackerData, also changes: [TrackerChange] = []
  ) async throws -> Meal {
    let today = LocalDay(now, in: clock.timeZone)
    let day = chosen ?? today
    let logged = data.summary(on: day).loggedTypes
    let type =
      day == today
      ? MealType.usual(at: now, in: clock.timeZone, logged: logged)
      : MealType.missed(logged: logged)
    let new = try Meal(id: id, type: type, foods: foods, day: day, loggedAt: now)
    if day == today {
      try await opened().save(new, also: changes)
    } else {
      try await opened().save(missed: new, today: today, also: changes)
    }
    // Another tap may have saved first, and then it is its meal that is kept.
    return (try? await read())?.meals.first { $0.id == id } ?? new
  }

  /// See `TrackerData.recentMeals`.
  public func recentMeals() async throws(StoreError) -> [Meal] {
    try await read().recentMeals
  }

  public func save(_ meal: Meal) async throws(StoreError) {
    try await opened().save(meal)
  }

  /// A meal of an earlier day, which earns nothing. See `TrackerStore.save(missed:today:)`.
  public func saveMissed(_ meal: Meal) async throws(StoreError) {
    try await opened().save(missed: meal, today: clock.today)
  }

  /// A meal left as it was is not written.
  public func change(_ meal: Meal, to new: Meal) async throws(StoreError) {
    guard new != meal else { return }
    try await opened().change(new, today: clock.today)
  }

  public func delete(_ meal: Meal) async throws(StoreError) {
    try await opened().delete(meal, today: clock.today)
  }

  /// Nil until "About you" has been saved.
  public func profile() async throws(StoreError) -> SavedProfile? {
    try await read().profile.get()
  }

  /// Nil until "About you" has been saved.
  public func details() async throws(StoreError) -> GoalDetails? {
    try await read().details()
  }

  /// Nil unless saved details are there and cannot be read, which entering them again puts
  /// right. Otherwise, whether a goal is being worked on beside them.
  public func goalBesideUnreadableDetails() async -> Bool? {
    guard let data = try? await read(), data.profile == .failure(.unreadableData) else {
      return nil
    }
    return (try? data.goal.get())?.activePlan != nil
  }

  /// Saves over details that cannot be read. `save` refuses to.
  public func replaceDetails(_ profile: Profile) async throws(StoreError) {
    let saved = SavedProfile(profile: profile, weighedOn: clock.today)
    try await opened().commit([.replaceProfile(saved)])
  }

  /// Throws only when nothing can be read.
  public func unit() async throws(StoreError) -> EnergyUnit {
    try await read().unit.get()
  }

  public func save(_ unit: EnergyUnit) async throws(StoreError) {
    try await opened().commit([.saveUnit(unit)])
  }

  public func requiresUnlock() async throws(StoreError) -> Bool {
    try await opened().requiresUnlock()
  }

  public func save(requiresUnlock: Bool) async throws(StoreError) {
    try await opened().commit([.saveRequiresUnlock(requiresUnlock)])
  }

  /// Saving what is already saved changes nothing.
  public func save(_ plan: GoalPlan) async throws(StoreError) {
    let goal = try await read().goal.get()
    guard let change = goal.after(.save(plan)) else { return }
    try await opened().commit([.saveGoal(change), .noteTarget(clock.today)])
  }

  /// A weight that differs from the saved one is the weight today. The same weight keeps the day
  /// it was given.
  public func save(_ profile: Profile) async throws(StoreError) {
    let old = try await self.profile()
    let isSameWeight = old?.profile.weight.tenths == profile.weight.tenths
    let day = isSameWeight ? old?.weighedOn : nil
    let saved = SavedProfile(profile: profile, weighedOn: day ?? clock.today)
    try await opened().commit([.saveProfile(saved)])
  }

  /// Keeps the weight as the weight now and moves the goal on. Refused like
  /// `TrackerChange.recordWeight`.
  public func record(_ weight: Weight) async throws(StoreError) -> WeighInResult {
    let held = try await read()
    let now = clock.now
    let weighIn = WeighIn(weight: weight, at: now, day: LocalDay(now, in: clock.timeZone))
    // A goal that is reached takes the target off the day.
    let changes: [TrackerChange] = [.recordWeight(weighIn), .noteTarget(weighIn.day)]
    try await opened().commit(changes)
    return WeighInResult(of: weighIn, saved: changes, over: held)
  }

  private func read() async throws(StoreError) -> TrackerData {
    try await opened().read()
  }

  private func opened() throws(StoreError) -> any TrackerStore {
    if let store { return store }
    let new = try open()
    store = new
    return new
  }
}
