/// What one date has earned towards Sprig's growth.
public enum Day: Hashable, Sendable {
  case empty
  /// A meal has been saved on it. `target` is the daily energy in force while it was the current
  /// day, or nil when there was none.
  case logged(target: Energy?)
  /// It is over and has earned all that it can.
  case closed

  public enum Event: Sendable {
    case mealSaved
    /// A meal has been added after the date was over.
    case mealMissed
    case targetSet(Energy?)
    /// A later date has been seen. `total` is of the meals that can be read.
    case over(total: Energy, isMissingMeals: Bool)
  }

  public struct Move: Hashable, Sendable {
    public let day: Day
    public let earns: Growth.Event?

    public init(_ day: Day, earns: Growth.Event? = nil) {
      self.day = day
      self.earns = earns
    }
  }

  /// The one way a day changes. Nil when nothing changes. Nothing leads out of `closed`, or back
  /// to `empty`, so that each award is earned once whatever the order of events.
  public func after(_ event: Event) -> Move? {
    switch (self, event) {
    case (.empty, .mealSaved):
      return Move(.logged(target: nil), earns: .firstMealOfDay)
    case (.empty, .mealMissed):
      // With no record, it could earn from the meal if the clock went back to it.
      return Move(.closed)
    case (.logged(let old), .targetSet(let new)):
      return old == new ? nil : Move(.logged(target: new))
    case (.logged(let target), .over(let total, let isMissingMeals)):
      let isNear = !isMissingMeals && target.map(total.isNear) == true
      return Move(.closed, earns: isNear ? .dayNearTarget : nil)
    default:
      return nil
    }
  }
}

extension Energy {
  /// Within the share of `target` that counts as near it, either side.
  func isNear(_ target: Energy) -> Bool {
    kilojoules.isWithin(percent: Rules.nearTargetPercent, of: target.kilojoules)
  }
}

/// Sprig's growth and the dates it has been earned on.
public struct DayLedger: Hashable, Sendable {
  public private(set) var growth: Growth
  /// A date that is not here is empty.
  public private(set) var days: [LocalDay: Day]

  public init(growth: Growth = Growth(), days: [LocalDay: Day] = [:]) {
    self.growth = growth
    self.days = days
  }

  /// Gives what the date earns by this, if anything.
  @discardableResult
  public mutating func record(_ event: Day.Event, on date: LocalDay) -> Growth.Event? {
    guard let move = (days[date] ?? .empty).after(event) else { return nil }
    days[date] = move.day
    if let earned = move.earns {
      growth = growth.after(earned)
    }
    return move.earns
  }

  /// The ledger once `changes` are made to what `held` has. Every store moves its own by this, in
  /// the same transaction as the changes.
  public func after(_ changes: [TrackerChange], on held: TrackerData) -> DayLedger {
    var ledger = self
    var meals = held.meals
    var goal = held.goal
    var closedBefore: LocalDay?
    for change in changes {
      switch change {
      case .addMeal(let meal):
        meals.append(meal)
        // A meal added to a date that is over was missed.
        if let closedBefore, meal.day < closedBefore {
          ledger.record(.mealMissed, on: meal.day)
        }
      case .changeMeal(let meal): meals = meals.map { $0.id == meal.id ? meal : $0 }
      case .deleteMeal(let id): meals.removeAll { $0.id == id }
      case .saveGoal(let move): goal = .success(move.open)
      case .recordWeight(let weighIn):
        guard case .success(let open) = goal, let move = open.after(.weighIn(weighIn.weight))
        else { break }
        // Each is earned once, as a goal's count of quarters only goes up.
        for _ in open.quartersPassed..<move.goal.quartersPassed {
          ledger.growth = ledger.growth.after(.milestone)
        }
        goal = .success(move.open)
      case .logDay(let date):
        // Meals saved without a record of the date earn nothing in hindsight.
        let hasMeals =
          meals.contains { $0.day == date } || held.unreadableMeals.contains(date)
        if ledger.days[date] == nil, hasMeals {
          ledger.days[date] = .logged(target: nil)
        }
        ledger.record(.mealSaved, on: date)
        ledger.noteTarget(of: goal, on: date)
      case .noteTarget(let date): ledger.noteTarget(of: goal, on: date)
      case .closeDays(let today):
        closedBefore = today
        for date in ledger.days.keys where date < today {
          let over = Day.Event.over(
            total: meals.total(on: date), isMissingMeals: held.isMissingMeals(on: date))
          ledger.record(over, on: date)
        }
      case .saveProfile, .replaceProfile, .saveUnit, .saveRequiresUnlock, .keepSavedMeal,
        .changeSavedMeal, .removeSavedMeal, .useSavedMeal:
        break
      }
    }
    return ledger
  }

  /// A goal that cannot be read leaves the date with the target it had.
  private mutating func noteTarget(of goal: Result<Goal, StoreError>, on date: LocalDay) {
    guard case .success(let goal) = goal else { return }
    record(.targetSet(goal.activePlan?.target), on: date)
  }
}

/// A date's record as a store keeps it, in plain values that are checked on the way back. All are
/// optional, so that a store can give back whatever it holds.
public struct DayRecord: Hashable, Sendable {
  /// Saved by these names, so they stay as they are.
  private enum State: String {
    case logged, closed
  }

  /// The date as yyyymmdd.
  public var date: Int?
  public var state: String?
  public var targetKilojoules: Int?

  public init(date: Int?, state: String?, targetKilojoules: Int?) {
    self.date = date
    self.state = state
    self.targetKilojoules = targetKilojoules
  }

  /// Nil for an empty day, as there is nothing to keep.
  public init?(_ day: Day, on date: LocalDay) {
    let key = Self.key(of: date)
    switch day {
    case .empty: return nil
    case .logged(let target):
      self.init(date: key, state: State.logged.rawValue, targetKilojoules: target?.kilojoules)
    case .closed:
      self.init(date: key, state: State.closed.rawValue, targetKilojoules: nil)
    }
  }

  public static func key(of date: LocalDay) -> Int {
    date.year * 10_000 + date.month * 100 + date.day
  }

  /// Nil when it says no date, so that nothing can be told from it.
  fileprivate var localDay: LocalDay? {
    date.flatMap { LocalDay(year: $0 / 10_000, month: $0 / 100 % 100, day: $0 % 100) }
  }

  /// One that cannot be read is taken as closed, so that it earns nothing and, as nothing leads
  /// out of closed, is never written over.
  fileprivate var day: Day {
    guard state == State.logged.rawValue else { return .closed }
    guard let targetKilojoules else { return .logged(target: nil) }
    guard let target = Energy(kilojoules: targetKilojoules), Rules.targets.contains(target)
    else { return .closed }
    return .logged(target: target)
  }
}

extension DayLedger {
  /// The ledger as a store read it back.
  public init(growth: Growth, records: [DayRecord]) {
    let days = records.compactMap { record in record.localDay.map { ($0, record.day) } }
    // Two records of one date cannot be told apart.
    self.init(growth: growth, days: Dictionary(days, uniquingKeysWith: { _, _ in .closed }))
  }
}

extension Growth {
  /// From the points of every saved row, or nil when growth cannot be told. There is no row
  /// until there is growth.
  public init?(saved points: [Int?]) {
    if points.isEmpty {
      self.init()
    } else {
      guard points.count == 1, let only = points[0], only > 0 else { return nil }
      self.init(points: only)
    }
  }
}
