import Foundation
import TestSupport
import Testing

@testable import Tracking

struct FixedClock: Clock {
  var now: Date
  var timeZone: TimeZone
  var elapsed = Duration.zero
}

/// Midday on a made-up day in Sydney.
let sydneyNoon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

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

  // Both ends of what a saved day can hold. An instant beyond them keeps the nearest day.
  @Test(arguments: [
    (-1e20, "01/01/0001"), (-Double.infinity, "01/01/0001"), (Double.nan, "01/01/0001"),
    (Date.distantPast.timeIntervalSince1970 - 1, "01/01/0001"), (1e12, "31/12/9999"),
    (1e20, "31/12/9999"), (Double.infinity, "31/12/9999"),
  ])
  func staysWithinTheYearsThatCanBeSaved(seconds: Double, shown: String) {
    #expect(LocalDay(Date(timeIntervalSince1970: seconds), in: zone("UTC")).text == shown)
  }

  // Gregorian all the way back, or a day could come out that the leap year check refuses.
  @Test func countsOldDatesTheGregorianWay() {
    let noon = Date(timeIntervalSince1970: -14_825_851_200)
    #expect(LocalDay(noon, in: zone("UTC")).text == "10/03/1500")
  }

  @Test func anyInstantAtAllGivesADayThatCanBeReadBack() {
    let zones = ["UTC", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Australia/Sydney"]
    #expect(
      checkProperty { random in
        let here = zone(zones.randomElement(using: &random)!)
        // Mostly around the years a calendar handles, sometimes far outside them.
        let reach = [1e10, 7e10, 3e11, 1e19].randomElement(using: &random)!
        let seconds = Double.random(in: -reach...reach, using: &random)
        let day = LocalDay(Date(timeIntervalSince1970: seconds), in: here)
        return LocalDay(year: day.year, month: day.month, day: day.day) == day
      })
  }

  // Foundation is right from the year 1600 on, so it can judge the arithmetic there.
  @Test func agreesWithTheSystemCalendar() {
    let zones = ["UTC", "Australia/Adelaide", "Australia/Lord_Howe", "America/St_Johns"]
    #expect(
      checkProperty(cases: 2000) { random in
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone(zones.randomElement(using: &random)!)
        let date = Date(timeIntervalSince1970: .random(in: -1.1e10...2.5e11, using: &random))
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = LocalDay(date, in: calendar.timeZone)
        return (day.year, day.month, day.day) == (parts.year!, parts.month!, parts.day!)
      })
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

  @Test(
    arguments: [
      ("02/01/2027", -1, "01/01/2027"), ("01/01/2027", -1, "31/12/2026"),
      ("28/02/2028", 1, "29/02/2028"), ("01/03/2027", -1, "28/02/2027"),
      ("02/01/2027", -7, "26/12/2026"), ("01/01/0001", -1, "01/01/0001"),
      ("31/12/9999", 1, "31/12/9999"), ("15/06/2027", Int.max, "31/12/9999"),
      ("15/06/2027", Int.min, "01/01/0001"), ("15/10/1582", -1, "14/10/1582"),
    ] as [(String, Int, String)])
  func isMovedByWholeDaysWithinTheYearsThatCanBeSaved(from: String, by: Int, to: String) {
    #expect(day(from).adding(days: by).text == to)
  }

  @Test(arguments: [
    ("02/01/2027", "Saturday", "January"), ("01/01/2027", "Friday", "January"),
    ("31/12/2026", "Thursday", "December"), ("01/01/1970", "Thursday", "January"),
    ("29/02/2028", "Tuesday", "February"), ("31/12/1969", "Wednesday", "December"),
  ])
  func namesItsWeekdayAndMonthInEnglish(date: String, weekday: String, month: String) {
    #expect(day(date).weekdayName == weekday)
    #expect(day(date).monthName == month)
  }

  @Test func aDayMovedBackAndForwardIsTheSameAndWeekdaysRepeat() {
    #expect(
      checkProperty(cases: 2000) { random in
        let start = anyDay(&random)
        let count = Int.random(in: -1_000...1_000, using: &random)
        return start.adding(days: count).adding(days: -count) == start
          && start.adding(days: 7 * count).weekdayName == start.weekdayName
          && (start.adding(days: count) > start) == (count > 0)
      })
  }

  // Foundation is right from the year 1600 on, so it can judge the arithmetic there.
  @Test func movesAndNamesDaysAsTheSystemCalendarDoes() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone("UTC")
    calendar.locale = Locale(identifier: "en_AU")
    #expect(
      checkProperty(cases: 2000) { random in
        let date = Date(timeIntervalSince1970: .random(in: -1.1e10...2.5e11, using: &random))
        let count = Int.random(in: -3_000...3_000, using: &random)
        let moved = LocalDay(date.addingTimeInterval(Double(count) * 86_400), in: zone("UTC"))
        let start = LocalDay(date, in: zone("UTC"))
        let parts = calendar.dateComponents([.weekday, .month], from: date)
        return start.adding(days: count) == moved
          && start.weekdayName == calendar.weekdaySymbols[parts.weekday! - 1]
          && start.monthName == calendar.monthSymbols[parts.month! - 1]
      })
  }
}

/// A day written as `LocalDay.text` writes it.
func day(_ text: String) -> LocalDay {
  let parts = text.split(separator: "/").map { Int($0)! }
  return LocalDay(year: parts[2], month: parts[1], day: parts[0])!
}

/// A day far enough from both ends of the years that can be saved to be moved by thousands.
func anyDay(_ random: inout SeededGenerator) -> LocalDay {
  LocalDay(
    Date(timeIntervalSince1970: .random(in: -6e10...2.5e11, using: &random)), in: zone("UTC"))
}
