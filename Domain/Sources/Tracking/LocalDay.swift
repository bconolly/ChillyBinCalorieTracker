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
    // Held just past both ends first, as the arithmetic cannot take any number at all.
    let seconds = Double.minimum(
      Double.maximum(instant.timeIntervalSince1970, -Self.farSeconds), Self.farSeconds)
    let offset = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: seconds))
    let parts = Self.gregorian(
      daysSince1970: Int(((seconds + Double(offset)) / 86_400).rounded(.down)))
    self =
      LocalDay(year: parts.year, month: parts.month, day: parts.day)
      ?? (seconds < 0 ? Self.earliest : Self.latest)
  }

  private static let earliest = LocalDay(year: 1, month: 1, day: 1)!
  private static let latest = LocalDay(year: 9999, month: 12, day: 31)!
  /// About 9,500 years, so beyond both ends as seen from 1970.
  private static let farSeconds = 3e11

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
