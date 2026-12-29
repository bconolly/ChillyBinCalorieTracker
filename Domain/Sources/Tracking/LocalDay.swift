import Foundation

/// What the time is and where the phone is, passed in so that the rules never read either.
public protocol Clock {
  var now: Date { get }
  var timeZone: TimeZone { get }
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
  public init(_ instant: Date, in timeZone: TimeZone) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day], from: instant)
    year = parts.year!
    month = parts.month!
    day = parts.day!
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
