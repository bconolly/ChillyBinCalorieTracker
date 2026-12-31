import Foundation
import TestSupport
import Testing

@testable import Tracking

private let sydney = zone("Australia/Sydney")

private func usual(_ time: String, logged: Set<MealType> = [], in timeZone: TimeZone = sydney)
  -> MealType
{
  .usual(at: instant(time), in: timeZone, logged: logged)
}

struct MealTypeTests {
  @Test func hasStoredNamesAndShownNames() {
    #expect(MealType.allCases.map(\.rawValue) == ["breakfast", "lunch", "dinner", "snack"])
    #expect(MealType.allCases.map(\.name) == ["Breakfast", "Lunch", "Dinner", "Snack"])
  }

  @Test(arguments: [
    ("00:00", MealType.snack), ("03:59", .snack), ("04:00", .breakfast), ("10:59", .breakfast),
    ("11:00", .lunch), ("14:59", .lunch), ("15:00", .snack), ("16:59", .snack),
    ("17:00", .dinner), ("20:59", .dinner), ("21:00", .snack), ("23:59", .snack),
  ])
  func isFilledInFromTheTime(time: String, type: MealType) {
    #expect(usual("2026-12-29T\(time):00+11:00") == type)
  }

  @Test func isASnackWhenThatMealIsAlreadyLogged() {
    let morning = "2026-12-29T07:00:00+11:00"
    #expect(usual(morning, logged: [.breakfast]) == .snack)
    #expect(usual(morning, logged: [.lunch, .dinner, .snack]) == .breakfast)
  }

  @Test func readsTheWallClockWherThePhoneIs() {
    let time = "2026-12-29T00:30:00Z"
    #expect(usual(time) == .lunch)
    #expect(usual(time, in: zone("Australia/Perth")) == .breakfast)
  }

  // Sydney's clocks go from 2 am to 3 am on 04/10/2026, and from 3 am to 2 am on 05/04/2026.
  @Test(arguments: [
    ("2026-10-03T16:59:00Z", MealType.snack), ("2026-10-03T17:00:00Z", .breakfast),
    ("2026-10-04T00:00:00Z", .lunch), ("2026-04-04T17:59:00Z", .snack),
    ("2026-04-04T18:00:00Z", .breakfast), ("2026-04-05T01:00:00Z", .lunch),
  ])
  func followsTheClocksThroughDaylightSaving(time: String, type: MealType) {
    #expect(usual(time) == type)
  }

  @Test(arguments: [Double.nan, .infinity, -.infinity, 1e300, -1e300])
  func givesATypeForAnyNumber(seconds: Double) {
    let type = MealType.usual(at: Date(timeIntervalSince1970: seconds), in: sydney)
    #expect(MealType.allCases.contains(type))
  }

  @Test func everyTimeOfDayGivesExactlyOneType() {
    let hours = [
      (MealType.breakfast, Rules.breakfastHours), (.lunch, Rules.lunchHours),
      (.dinner, Rules.dinnerHours),
    ]
    #expect(
      checkProperty { random in
        let seconds = Int.random(in: 0..<86_400, using: &random)
        let day = Int.random(in: -40_000...40_000, using: &random)
        let at = Date(timeIntervalSince1970: Double(day * 86_400 + seconds))
        let timed = hours.filter { $0.1.contains(seconds / 3600) }.map(\.0)
        return timed.count <= 1
          && MealType.usual(at: at, in: zone("UTC")) == (timed.first ?? .snack)
      })
  }

  @Test func aTypeAlreadyLoggedIsNeverFilledInAgainExceptSnack() {
    #expect(
      checkProperty { random in
        let logged = Set(MealType.allCases.filter { _ in Bool.random(using: &random) })
        let at = Date(timeIntervalSince1970: .random(in: -4e9...4e9, using: &random))
        let type = MealType.usual(at: at, in: sydney, logged: logged)
        let free = MealType.usual(at: at, in: sydney)
        return (type == .snack || !logged.contains(type))
          && type == (logged.contains(free) ? .snack : free)
      })
  }
}
