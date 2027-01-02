import Foundation
import TestSupport
import Testing

@testable import Tracking

private func date(_ day: Int) -> LocalDay {
  LocalDay(year: 2027, month: 1, day: day)!
}

private func energy(_ kilojoules: Int) -> Energy {
  Energy(kilojoules: kilojoules)!
}

struct DayTests {
  private typealias Case = (Day, Day.Event, Day.Move?)

  private static let target = energy(8000)
  private static let near = Day.Event.over(total: energy(8000), isMissingMeals: false)

  @Test(
    arguments: [
      (.empty, .mealSaved, .init(.logged(target: nil), earns: .firstMealOfDay)),
      (.empty, .targetSet(target), nil),
      (.empty, near, nil),
      (.logged(target: target), .mealSaved, nil),
      (.logged(target: nil), .targetSet(target), .init(.logged(target: target))),
      (.logged(target: target), .targetSet(nil), .init(.logged(target: nil))),
      (.logged(target: target), near, .init(.closed, earns: .dayNearTarget)),
      (.logged(target: nil), near, .init(.closed)),
      (.closed, .mealSaved, nil),
      (.closed, .targetSet(target), nil),
      (.closed, near, nil),
      (.empty, .mealMissed, .init(.closed)),
      (.logged(target: target), .mealMissed, nil),
      (.closed, .mealMissed, nil),
    ] as [Case])
  func movesAsTheTableSaysAndRefusesTheRest(day: Day, event: Day.Event, move: Day.Move?) {
    #expect(day.after(event) == move)
  }

  /// Within 10% of the target, either side.
  @Test(arguments: [
    (7199, false), (7200, true), (8000, true), (8800, true), (8801, false), (0, false),
    (Int.max, false),
  ])
  func earnsTheExtraOnlyNearItsTarget(total: Int, earns: Bool) {
    let over = Day.Event.over(total: energy(total), isMissingMeals: false)
    let move = Day.logged(target: Self.target).after(over)
    #expect(move == Day.Move(.closed, earns: earns ? .dayNearTarget : nil))
  }

  @Test func aDayMissingMealsEarnsNoExtra() {
    let over = Day.Event.over(total: Self.target, isMissingMeals: true)
    #expect(Day.logged(target: Self.target).after(over) == Day.Move(.closed))
  }
}

private struct Award: Hashable {
  let date: LocalDay
  let event: Growth.Event
}

struct DayLedgerTests {
  private static func randomEvent(_ random: inout SeededGenerator) -> Day.Event {
    let target = [nil, energy(8000), energy(9000)].randomElement(using: &random)!
    switch Int.random(in: 0..<3, using: &random) {
    case 0: return .mealSaved
    case 1: return .targetSet(target)
    default:
      let total = [0, 4000, 8000, 12_000].randomElement(using: &random)!
      return .over(total: energy(total), isMissingMeals: Int.random(in: 0..<4, using: &random) == 0)
    }
  }

  /// Few dates, taken in any order, as a phone's clock may be set back and forth.
  @Test func aDateEarnsEachAwardOnceAndGrowthOnlyGoesUp() {
    #expect(
      checkProperty { random in
        var ledger = DayLedger()
        var awards: [Award] = []
        for _ in 0..<Int.random(in: 0...60, using: &random) {
          let day = date(.random(in: 1...4, using: &random))
          let before = ledger
          if let event = ledger.record(Self.randomEvent(&random), on: day) {
            awards.append(Award(date: day, event: event))
          }
          guard ledger.growth.points >= before.growth.points else { return false }
          if before.days[day] == .closed, ledger != before { return false }
        }
        let expected = awards.reduce(into: Growth()) { $0 = $0.after($1.event) }
        return Set(awards).count == awards.count && ledger.growth == expected
      })
  }

  @Test func anOverTargetDayStillEarnsItsTwo() {
    #expect(
      checkProperty { random in
        let target = energy(.random(in: 5000...20_000, using: &random))
        let over = target.kilojoules + target.kilojoules / 10
        let total = energy(.random(in: (over + 1)...80_000, using: &random))
        var ledger = DayLedger()
        ledger.record(.mealSaved, on: date(1))
        ledger.record(.targetSet(target), on: date(1))
        ledger.record(.over(total: total, isMissingMeals: false), on: date(1))
        return ledger.growth.points == 2 && ledger.days[date(1)] == .closed
      })
  }
}

struct DayRecordTests {
  @Test func readsBackEveryDayItWrites() throws {
    #expect(
      try checkProperty { random in
        let date = randomDay(&random)
        let target = Energy(kilojoules: .random(in: 6000...40_000, using: &random))!
        let day = [Day.logged(target: target), .logged(target: nil), .closed]
          .randomElement(using: &random)!
        let record = try #require(DayRecord(day, on: date))
        let ledger = DayLedger(growth: Growth(), records: [record])
        return ledger.days == [date: day]
      })
  }

  @Test func anEmptyDayHasNoRecord() {
    #expect(DayRecord(.empty, on: date(1)) == nil)
  }

  /// So that it earns nothing and, as nothing leads out of closed, is never written over.
  @Test(arguments: [
    DayRecord(date: 20_270_101, state: "other", targetKilojoules: nil),
    DayRecord(date: 20_270_101, state: nil, targetKilojoules: nil),
    DayRecord(date: 20_270_101, state: "logged", targetKilojoules: -1),
    DayRecord(date: 20_270_101, state: "logged", targetKilojoules: 0),
    DayRecord(
      date: 20_270_101, state: "logged",
      targetKilojoules: Rules.highestTarget.kilojoules + 1),
    DayRecord(date: 20_270_101, state: "logged", targetKilojoules: .max),
  ])
  func takesADayThatCannotBeReadAsClosed(record: DayRecord) {
    #expect(DayLedger(growth: Growth(), records: [record]).days == [date(1): .closed])
  }

  @Test func takesTwoRecordsOfADateAsClosedAndPassesOverOneWithNoDate() throws {
    let logged = try #require(DayRecord(.logged(target: nil), on: date(1)))
    let undated = [nil, 0, 20_271_301, -1].map {
      DayRecord(date: $0, state: "logged", targetKilojoules: nil)
    }
    let ledger = DayLedger(growth: Growth(), records: [logged, logged] + undated)
    #expect(ledger.days == [date(1): .closed])
  }

  /// Nothing is saved until there is growth, so a saved 0 is damage, as is what a column of the
  /// wrong type reads as.
  @Test(
    arguments: [
      ([], 0), ([2], 2), ([nil], nil), ([0], nil), ([-1], nil), ([Int.max], nil), ([2, 2], nil),
    ] as [([Int?], Int?)])
  func readsSavedGrowthOrSaysItCannot(saved: [Int?], points: Int?) {
    #expect(Growth(saved: saved)?.points == points)
  }
}
