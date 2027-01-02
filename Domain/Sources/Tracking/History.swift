/// The days History lists, with the average of the last few before today. Every day but today that
/// has a meal is listed, so one dated after today, as after travel, is too.
public struct History: Hashable, Sendable {
  /// One day's row.
  public struct Day: Identifiable, Hashable, Sendable {
    /// With no target, as a row says none.
    private let summary: DaySummary
    /// Whether a meal dated this day cannot be read.
    private let hasUnreadable: Bool

    fileprivate init(_ summary: DaySummary, hasUnreadable: Bool) {
      self.summary = summary
      self.hasUnreadable = hasUnreadable
    }

    public var day: LocalDay { summary.day }
    public var id: LocalDay { day }
    public var mealCount: Int { summary.meals.count }
    public var total: Energy { summary.total }
    public var isMissingMeals: Bool { summary.isMissingMeals }
    fileprivate var totalLead: String { summary.totalLead }

    /// For example "Friday 01/01/2027".
    public var title: String { "\(day.weekdayName) \(day.text)" }

    public var note: String {
      switch mealCount {
      case 0: hasUnreadable ? "Can't be read" : "Nothing logged"
      case 1: "1 meal"
      default: "\(mealCount) meals"
      }
    }

    /// Nil where there is no total to show, as nothing is logged.
    public var totalText: String? {
      isTotalled ? totalLead + total.text(in: summary.unit) : nil
    }

    public var spokenTotal: String? {
      isTotalled ? summary.spokenTotal : nil
    }

    private var isTotalled: Bool { mealCount > 0 || hasUnreadable }
  }

  /// The days shown of one month.
  public struct Month: Identifiable, Hashable, Sendable {
    /// For example "January 2027".
    public let name: String
    public fileprivate(set) var days: [Day]

    public var id: String { name }
  }

  /// The average of the logged days among the last few before today.
  public struct Average: Hashable, Sendable {
    /// A day is logged when it has a meal.
    public let daysLogged: Int
    /// Nil when no day is logged.
    public let average: Energy?
    public let unit: EnergyUnit
    /// The target now in force.
    public let target: Energy?
    private let lead: String
    private let isUnreadable: Bool

    fileprivate init(of days: [Day], unit: EnergyUnit, target: Energy?) {
      let logged = days.filter { $0.mealCount > 0 }
      daysLogged = logged.count
      let total = logged.map(\.total).reduce(.zero, +)
      average =
        logged.isEmpty
        ? nil : Energy(figure: total.figure(in: unit, sharedBy: logged.count), in: unit)
      self.unit = unit
      self.target = target
      lead = logged.first(where: \.isMissingMeals)?.totalLead ?? ""
      isUnreadable = logged.isEmpty && days.contains { $0.totalText != nil }
    }

    public var heading: String { "Last \(Rules.recentDays) days" }

    /// The large figure, for example "1,870".
    public var figureText: String? {
      average.map { lead + $0.figureText(in: unit) }
    }

    /// What follows the figure, or what is said in its place.
    public var words: String {
      if average != nil { return "\(unit.symbol) a day on average" }
      let days = "the last \(Rules.recentDays) days"
      return isUnreadable ? "No meal of \(days) can be read" : "Nothing logged in \(days)"
    }

    /// The smaller line under it. Nil when there is nothing to say there.
    public var note: String? {
      let parts = [logged, target.map { "Target \($0.text(in: unit))." }].compactMap(\.self)
      return parts.isEmpty ? nil : parts.joined(separator: target == nil ? "" : ". ")
    }

    /// All of it, with the unit in words.
    public var spoken: String {
      guard let average else {
        return [words, target.map { "Target \($0.spoken(in: unit))." }].compactMap(\.self)
          .joined(separator: ". ")
      }
      let figure = lead.lowercased() + average.spoken(in: unit)
      let goal = target.map { "Target \($0.spoken(in: unit))." }
      return ["\(heading), \(figure) a day on average", logged, goal].compactMap(\.self)
        .joined(separator: ". ")
    }

    private var logged: String? {
      guard daysLogged > 0 else { return nil }
      return "\(daysLogged) \(daysLogged == 1 ? "day" : "days") logged"
    }
  }

  /// Newest first.
  public let days: [Day]
  public let average: Average
  /// Why a total listed may be short. Nil where none is.
  public let unreadableNote: String?

  /// The first `count` days, grouped by their month.
  public func months(first count: Int) -> [Month] {
    var months: [Month] = []
    for day in days.prefix(count) {
      let name = "\(day.day.monthName) \(day.day.year)"
      if months.last?.name == name {
        months[months.count - 1].days.append(day)
      } else {
        months.append(Month(name: name, days: [day]))
      }
    }
    return months
  }

  public func hasMore(than count: Int) -> Bool {
    days.count > count
  }
}

extension TrackerData {
  /// Every other day with a meal, read or not, and each of the last few before today.
  public func history(on today: LocalDay) -> History {
    // Gone through once, so that years of meals stay quick.
    let meals = Dictionary(grouping: self.meals, by: \.day)
    let unreadable = Set(unreadableMeals.compactMap(\.self))
    var recent = Set((1...Rules.recentDays).map { today.adding(days: -$0) })
    // At the first day of all, the days before it are held there.
    recent.remove(today)
    var dates = recent.union(meals.keys).union(unreadable)
    dates.remove(today)
    let days = dates.sorted(by: >).map { date in
      History.Day(
        summary(on: date, of: meals[date] ?? [], dailyEnergy: .success(nil)),
        hasUnreadable: unreadable.contains(date))
    }
    let average = History.Average(
      of: days.filter { recent.contains($0.day) }, unit: shownUnit,
      target: (try? dailyEnergy.get()) ?? nil)
    let note =
      days.contains(where: \.isMissingMeals)
      ? TrackerData.unreadableMealsNote(unreadableMeals.count) : nil
    return History(days: days, average: average, unreadableNote: note)
  }
}
