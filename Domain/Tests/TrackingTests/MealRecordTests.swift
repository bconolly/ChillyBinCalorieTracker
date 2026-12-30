import Foundation
import TestSupport
import Testing

@testable import Tracking

private let day = LocalDay(year: 2027, month: 1, day: 2)!
/// 8:00 in Sydney, and 21:00 the day before in UTC.
private let morning = Date(timeIntervalSince1970: 1_798_837_200)
private let sydney = TimeZone(identifier: "Australia/Sydney")!
private let id = UUID()

private func read(_ record: MealRecord, in zone: TimeZone = sydney) -> Meal? {
  record.meal(id: id, day: day, loggedAt: morning, timeZone: zone)
}

private func meal(_ foods: [MealFood], _ type: MealType = .dinner) throws -> Meal {
  try Meal(id: id, type: type, foods: foods, day: day, loggedAt: morning)
}

/// As a store holds it, with some columns other than a meal would write.
private func record(
  like meal: Meal, name: String?? = nil, kilojoules: Int?? = nil, type: String?? = nil,
  foods: Data?? = nil
) -> MealRecord {
  let own = MealRecord(meal)
  return MealRecord(
    name: name ?? own.name, kilojoules: kilojoules ?? own.kilojoules, type: type ?? own.type,
    foods: foods ?? own.foods)
}

/// Names and amounts with what a text format could trip over.
private func randomFoods(_ random: inout SeededGenerator) throws -> [MealFood] {
  let names = ["Toast", "Crème", "Cre\u{300}me", "寿司", "👩‍🍳 pie", "\"A\"; {B} \\ /", "A and B"]
  return try (0..<Int.random(in: 1...30, using: &random)).map { _ in
    try MealFood(
      name: names.randomElement(using: &random)!,
      amount: (names + [""]).randomElement(using: &random)!,
      energy: Energy(kilojoules: .random(in: 0...2000, using: &random))!)
  }
}

private func scalars(_ foods: [MealFood]) -> [[Unicode.Scalar]] {
  foods.flatMap { [Array($0.name.unicodeScalars), Array($0.amount.unicodeScalars)] }
}

struct MealRecordTests {
  @Test func whatGoesInComesOut() throws {
    #expect(
      try checkProperty { random in
        let type = MealType.allCases.randomElement(using: &random)!
        let saved = try meal(randomFoods(&random), type)
        let back = read(MealRecord(saved))
        return back == saved && scalars(back?.foods ?? []) == scalars(saved.foods)
      })
  }

  @Test func damagedBytesNeverGiveAnotherMeal() throws {
    #expect(
      try checkProperty(cases: 2000) { random in
        let saved = try meal(randomFoods(&random))
        var bytes = try #require(MealRecord(saved).foods)
        let at = Int.random(in: 0..<bytes.count, using: &random)
        switch Int.random(in: 0..<3, using: &random) {
        case 0: bytes[at] ^= .random(in: 1...255, using: &random)
        case 1: bytes = bytes.prefix(at)
        default: bytes.insert(.random(in: .min ... .max, using: &random), at: at)
        }
        return read(record(like: saved, foods: bytes)) == nil
      })
  }

  @Test func anyBytesAreADamagedMeal() throws {
    let toast = try meal([MealFood(name: "Toast", energy: .zero)])
    #expect(
      checkProperty { random in
        let bytes = Data(
          (0..<Int.random(in: 0...200, using: &random)).map { _ in
            UInt8.random(in: .min ... .max, using: &random)
          })
        return read(record(like: toast, foods: bytes)) == nil
      })
  }

  @Test(arguments: [
    "", "[]", "[{}]", #"[{"name":" ","amount":"","kilojoules":0}]"#,
    #"[{"name":"A","amount":"","kilojoules":-1}]"#, String(repeating: "[", count: 100_000),
    #"[{"name":"A","amount":"","kilojoules":0}]"# + String(repeating: " ", count: 1_000_000),
  ])
  func wellSummedBytesThatAreNoFoodsAreADamagedMeal(json: String) throws {
    let toast = try meal([MealFood(name: "Toast", energy: .zero)])
    #expect(read(record(like: toast, foods: MealRecord.sealed(Data(json.utf8)))) == nil)
  }

  @Test func aRowWhoseColumnsDisagreeWithItsFoodsIsDamaged() throws {
    let saved = try meal([MealFood(name: "Toast", energy: Energy(kilojoules: 100)!)])
    #expect(read(record(like: saved)) == saved)
    #expect(read(record(like: saved, kilojoules: 101)) == nil)
    #expect(read(record(like: saved, kilojoules: .some(nil))) == nil)
    #expect(read(record(like: saved, name: .some(nil))) == nil)
    #expect(read(record(like: saved, name: " ")) == nil)
  }

  @Test func aRowWithNoFoodsIsOneFoodOfItsNameAndEnergy() throws {
    let row = MealRecord(name: " Toast; jam ", kilojoules: 1234, type: nil, foods: nil)
    let back = try #require(read(row))
    #expect(back.foods.map(\.name) == [" Toast; jam "])
    #expect(back.foods.map(\.amount) == [""])
    #expect(back.energy.kilojoules == 1234)
    #expect(read(MealRecord(name: nil, kilojoules: 1, type: nil, foods: nil)) == nil)
    #expect(read(MealRecord(name: "A", kilojoules: -1, type: nil, foods: nil)) == nil)
  }

  @Test(arguments: [nil, "", "brunch", "Lunch"] as [String?])
  func aMissingOrUnknownTypeIsThatOfTheTimeWhereThePhoneIs(type: String?) throws {
    let saved = try meal([MealFood(name: "Toast", energy: .zero)])
    let row = record(like: saved, type: .some(type))
    #expect(read(row)?.type == .breakfast)
    #expect(read(row, in: .gmt)?.type == .snack)
    #expect(read(row)?.foods == saved.foods)
  }

  /// So that nothing that can be entered is refused when it is read back.
  @Test func theLimitsForEnteringAreWithinThoseForReadingBack() throws {
    #expect(Rules.foodsInAMeal.upperBound <= Meal.mostSavedFoods)
    #expect(Meal.mostNameScalars <= Meal.mostSavedNameScalars)
    #expect(Meal.mostScalarsPerCharacter * Rules.longestAmount <= Meal.mostSavedNameScalars)
    #expect(Energy.mostPerMeal.kilojoules <= Meal.mostSavedKilojoules)
    let character = "𝐞\u{1D165}\u{1D166}\u{1D167}"
    let name = String(repeating: character, count: Meal.longestName)
    let amount = String(repeating: character, count: Rules.longestAmount)
    let food = try MealFood(
      name: name, amount: amount,
      energy: Energy(
        kilojoules: Energy.mostPerMeal.kilojoules / Rules.foodsInAMeal.upperBound)!)
    let largest = try meal(Array(repeating: food, count: Rules.foodsInAMeal.upperBound))
    #expect(try #require(MealRecord(largest).foods).count <= MealRecord.mostFoodsBytes)
    #expect(read(MealRecord(largest)) == largest)
  }
}
