import Foundation
import TestSupport
import Testing

@testable import Tracking

struct FixedClock: Clock {
  var now: Date
  var timeZone: TimeZone
}

func zone(_ name: String) -> TimeZone {
  TimeZone(identifier: name)!
}

func instant(_ text: String) -> Date {
  try! Date(text, strategy: .iso8601)
}

struct LocalDayTests {
  @Test(arguments: [
    ("Australia/Sydney", "01/01/2027"), ("Australia/Adelaide", "01/01/2027"),
    ("Australia/Brisbane", "31/12/2026"), ("Australia/Perth", "31/12/2026"), ("UTC", "31/12/2026"),
  ])
  func isTheDateWhereThePhoneIs(name: String, shown: String) {
    #expect(LocalDay(instant("2026-12-31T13:30:00Z"), in: zone(name)).text == shown)
  }

  // Sydney leaves daylight saving on 4 April 2027 and starts it again on 3 October 2027.
  @Test(arguments: [
    ("2027-04-03T12:59:59Z", "03/04/2027"), ("2027-04-03T13:00:00Z", "04/04/2027"),
    ("2027-04-04T13:59:59Z", "04/04/2027"), ("2027-04-04T14:00:00Z", "05/04/2027"),
    ("2027-10-02T13:59:59Z", "02/10/2027"), ("2027-10-02T14:00:00Z", "03/10/2027"),
    ("2027-10-03T12:59:59Z", "03/10/2027"), ("2027-10-03T13:00:00Z", "04/10/2027"),
  ])
  func turnsAtLocalMidnightAcrossDaylightSaving(time: String, shown: String) {
    #expect(LocalDay(instant(time), in: zone("Australia/Sydney")).text == shown)
  }

  @Test func acceptsOnlyRealDates() {
    #expect(LocalDay(year: 2028, month: 2, day: 29)?.text == "29/02/2028")
    #expect(LocalDay(year: 2000, month: 2, day: 29) != nil)
    #expect(LocalDay(year: 987, month: 3, day: 5)?.text == "05/03/0987")
    for (year, month, day) in [
      (2027, 2, 29), (2100, 2, 29), (2027, 4, 31), (2027, 13, 1), (2027, 0, 1), (2027, 1, 0),
      (0, 1, 1), (10_000, 1, 1),
    ] {
      #expect(LocalDay(year: year, month: month, day: day) == nil)
    }
  }

  @Test func ordersByYearThenMonthThenDay() throws {
    let days = try [(2026, 12, 31), (2027, 1, 2), (2027, 2, 1)].map {
      try #require(LocalDay(year: $0.0, month: $0.1, day: $0.2))
    }
    #expect(days.shuffled().sorted() == days)
  }

  @Test func theClockGivesToday() {
    let clock = FixedClock(now: instant("2026-12-31T13:30:00Z"), timeZone: zone("Australia/Sydney"))
    #expect(clock.today.text == "01/01/2027")
  }

  @Test func everyDayIsARealDateAndNeverRunsBackwards() {
    let zones = ["Australia/Sydney", "Australia/Lord_Howe", "Australia/Perth", "Pacific/Auckland"]
    #expect(
      checkProperty { random in
        let here = zone(zones.randomElement(using: &random)!)
        let first = Date(timeIntervalSince1970: .random(in: 0...4e9, using: &random))
        let later = first.addingTimeInterval(.random(in: 0...200_000, using: &random))
        let day = LocalDay(first, in: here)
        return LocalDay(year: day.year, month: day.month, day: day.day) == day
          && day <= LocalDay(later, in: here) && day.text.count == 10
      })
  }
}
