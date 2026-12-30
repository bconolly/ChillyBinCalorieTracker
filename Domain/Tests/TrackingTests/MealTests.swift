import Foundation
import TestSupport
import Testing

@testable import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func meal(_ name: String = "Toast", calories: Int = 250, at clock: FixedClock = noon)
  throws -> Meal
{
  try Meal(
    name: name, energy: #require(Energy(calories: calories)), clock: clock, type: .snack)
}

struct MealTests {
  @Test func recordsWhatWasEatenAndWhen() throws {
    let toast = try meal("  Toast \n")
    #expect(toast.name == "Toast")
    #expect(toast.energy.calories == 250)
    #expect(toast.loggedAt == noon.now)
    #expect(toast.day.text == "29/12/2026")
    #expect(try meal().id != meal().id)
  }

  @Test(arguments: [
    "Toast", "Fish & chips", "Crème brûlée", "Pho (large)", "寿司", "🍕", "👩‍🍳 special",
    String(repeating: "a", count: 160), String(repeating: "e\u{301}", count: 160),
  ])
  func takesOrdinaryNames(name: String) throws {
    #expect(try meal(name).name == name)
  }

  @Test(arguments: [
    ("", Meal.Refusal.noName), ("   ", .noName), ("\u{200D}", .noName), ("\u{301}", .noName),
    (String(repeating: "a", count: 161), .nameTooLong),
    // One character of more code points than any name needs.
    ("a" + String(repeating: "\u{301}", count: 640), .nameTooLong),
    ("Toast\nJam", .nameNotPlain), ("Toast\u{0}", .nameNotPlain),
    ("Toast\u{202E}", .nameNotPlain), ("To\u{200B}ast", .nameNotPlain),
    ("Toast\u{2028}Jam", .nameNotPlain),
  ])
  func refusesBadNames(name: String, refusal: Meal.Refusal) {
    #expect(throws: refusal) { try meal(name) }
  }

  @Test func refusesMoreEnergyThanAMealCanHave() throws {
    #expect(try meal(calories: 20_000).energy == .mostPerMeal)
    #expect(try meal(calories: 0).energy == .zero)
    #expect(throws: Meal.Refusal.tooMuchEnergy) { try meal(calories: 20_001) }
  }

  @Test(arguments: [Double.nan, .infinity, -.infinity])
  func refusesATimeThatIsNoTime(seconds: Double) {
    let clock = FixedClock(now: Date(timeIntervalSince1970: seconds), timeZone: noon.timeZone)
    #expect(throws: Meal.Refusal.noTime) { try meal(at: clock) }
  }

  @Test func staysOnItsDayWhenThePhoneMoves() throws {
    var clock = FixedClock(
      now: instant("2026-12-31T13:30:00Z"), timeZone: zone("Australia/Sydney"))
    let supper = try meal(at: clock)
    clock.timeZone = zone("Australia/Perth")
    #expect(supper.day.text == "01/01/2027")
    #expect([supper].total(on: supper.day) == supper.energy)
    #expect([supper].total(on: clock.today) == .zero)
  }

  @Test func aDayWithNoMealsTotalsZero() {
    #expect([Meal]().total(on: noon.today) == .zero)
  }

  @Test func aDaysTotalIsTheSumOfItsMealsInAnyOrder() {
    let zones = ["Australia/Sydney", "Australia/Perth"]
    #expect(
      checkProperty { random in
        var meals: [Meal] = []
        var expected = 0
        for _ in 0..<Int.random(in: 0...30, using: &random) {
          let clock = FixedClock(
            now: noon.now.addingTimeInterval(.random(in: -100_000...100_000, using: &random)),
            timeZone: zone(zones.randomElement(using: &random)!))
          let kilojoules = Int.random(in: 0...Energy.mostPerMeal.kilojoules, using: &random)
          let energy = Energy(kilojoules: kilojoules)!
          meals.append(try! Meal(name: "Sample", energy: energy, clock: clock, type: .snack))
          if LocalDay(clock.now, in: clock.timeZone) == noon.today { expected += kilojoules }
        }
        return meals.total(on: noon.today).kilojoules == expected
          && meals.shuffled(using: &random).total(on: noon.today).kilojoules == expected
      })
  }
}
