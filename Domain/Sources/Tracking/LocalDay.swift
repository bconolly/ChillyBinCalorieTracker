import Foundation

/// What the time is and where the phone is, passed in so that the rules never read either.
public protocol Clock {
  var now: Date { get }
  var timeZone: TimeZone { get }
  /// Time since some fixed point, which nobody can set and which runs on while the phone sleeps.
  var elapsed: Duration { get }
}

extension Clock {
  public var today: LocalDay {
    LocalDay(now, in: timeZone)
  }
}

/// A date on the calendar, with no time or zone. It is worked out once, when something happens,
/// and kept, so that travel or daylight saving never moves it to another day.
public struct LocalDay: Hashable, Comparable, Sendable {
  public let year: Int
  public let month: Int
  public let day: Int

  public init?(year: Int, month: Int, day: Int) {
    let isLeap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    let lengths = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    guard (1...9999).contains(year), (1...12).contains(month),
      (1...lengths[month - 1]).contains(day)
    else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  /// The date at that instant in that zone. Always Gregorian, whatever calendar the phone uses.
  /// An instant outside the years 1 to 9999 gives the nearest day in them, so that whatever is
  /// saved can be read back.
  public init(_ instant: Date, in timeZone: TimeZone) {
    let seconds = Self.wallSeconds(instant, in: timeZone)
    self.init(daysSince1970: Int((seconds / 86_400).rounded(.down)))
  }

  /// A count beyond the years 1 to 9999 gives the nearest day in them.
  private init(daysSince1970: Int) {
    let parts = Self.gregorian(daysSince1970: daysSince1970)
    self =
      LocalDay(year: parts.year, month: parts.month, day: parts.day)
      ?? (daysSince1970 < 0 ? Self.earliest : Self.latest)
  }

  /// The date that many days later, or earlier where `days` is negative, within the years 1 to
  /// 9999.
  public func adding(days: Int) -> LocalDay {
    // Held first, as the arithmetic cannot take any number at all.
    let held = min(max(days, -Self.farDays), Self.farDays)
    return LocalDay(daysSince1970: daysSince1970 + held)
  }

  /// In English whatever the phone's region, as the rest of the app is.
  public var weekdayName: String {
    // 1 January 1970 was a Thursday.
    Self.weekdays[(daysSince1970 % 7 + 11) % 7]
  }

  public var monthName: String {
    Self.months[month - 1]
  }

  private static let weekdays = [
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
  ]
  private static let months = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December",
  ]

  /// Seconds since 1970 as a clock on the wall in that zone counts them. Any number at all is
  /// taken, and one far outside the years above is held just past them.
  static func wallSeconds(_ instant: Date, in timeZone: TimeZone) -> Double {
    // Held first, as the arithmetic cannot take any number at all.
    let seconds = Double.minimum(
      Double.maximum(instant.timeIntervalSince1970, -farSeconds), farSeconds)
    return seconds + Double(timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: seconds)))
  }

  private static let earliest = LocalDay(year: 1, month: 1, day: 1)!
  private static let latest = LocalDay(year: 9999, month: 12, day: 31)!
  /// About 9,500 years, so beyond both ends as seen from 1970.
  private static let farSeconds = 3e11
  /// More days than there are between the two ends.
  private static let farDays = 4_000_000

  /// Howard Hinnant's `civil_from_days`. Foundation's calendars give Julian dates before 1582,
  /// whose leap days the check above would refuse.
  private static func gregorian(daysSince1970: Int) -> (year: Int, month: Int, day: Int) {
    // Counted from 1 March of year 0, so that a leap day is the last day of its year.
    let days = daysSince1970 + 719_468
    let cycle = (days >= 0 ? days : days - 146_096) / 146_097
    let ofCycle = days - cycle * 146_097
    let yearOfCycle = (ofCycle - ofCycle / 1460 + ofCycle / 36_524 - ofCycle / 146_096) / 365
    let ofYear = ofCycle - (365 * yearOfCycle + yearOfCycle / 4 - yearOfCycle / 100)
    let fromMarch = (5 * ofYear + 2) / 153
    let month = fromMarch < 10 ? fromMarch + 3 : fromMarch - 9
    let year = yearOfCycle + cycle * 400 + (month <= 2 ? 1 : 0)
    return (year, month, ofYear - (153 * fromMarch + 2) / 5 + 1)
  }

  /// Howard Hinnant's `days_from_civil`, the other way from `gregorian`.
  private var daysSince1970: Int {
    let fromMarch = month > 2 ? month - 3 : month + 9
    let marchYear = month > 2 ? year : year - 1
    // The year 0, which January and February of year 1 count from, is in the cycle before.
    let cycle = (marchYear >= 0 ? marchYear : marchYear - 399) / 400
    let yearOfCycle = marchYear - cycle * 400
    let ofYear = (153 * fromMarch + 2) / 5 + day - 1
    let ofCycle = yearOfCycle * 365 + yearOfCycle / 4 - yearOfCycle / 100 + ofYear
    return cycle * 146_097 + ofCycle - 719_468
  }

  /// dd/mm/yyyy, whatever the phone's region.
  public var text: String {
    "\(Self.padded(day, 2))/\(Self.padded(month, 2))/\(Self.padded(year, 4))"
  }

  public static func < (left: LocalDay, right: LocalDay) -> Bool {
    (left.year, left.month, left.day) < (right.year, right.month, right.day)
  }

  private static func padded(_ number: Int, _ width: Int) -> String {
    let digits = String(number)
    return String(repeating: "0", count: max(0, width - digits.count)) + digits
  }
}
