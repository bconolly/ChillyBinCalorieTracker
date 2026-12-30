import Foundation
import TestSupport
import Testing

@testable import Tracking

/// A row as the file holds it, so that a test can spoil any part of it.
private struct Row {
  var id = "F1"
  var name = "Toast"
  var kilojoules = 1000
  var serves: [(label: String, tenths: Int)] = [("1 slice", 270)]

  var json: [Any] { [id, name, kilojoules, serves.map { [$0.label, $0.tenths] as [Any] }] }

  static func random(_ number: Int, _ random: inout SeededGenerator) -> Row {
    Row(
      id: "F\(number)",
      name: "Food \(number), \(["raw", "crème", "寿司"].randomElement(using: &random)!)",
      kilojoules: .random(in: 0...Rules.mostEnergyPer100g.kilojoules, using: &random),
      serves: (0..<Int.random(in: 1...4, using: &random)).map {
        ("serve \($0)", .random(in: 1...Rules.heaviestServeTenths, using: &random))
      })
  }
}

private func file(_ groups: [[Row]]) -> Data {
  try! JSONSerialization.data(withJSONObject: groups.map { $0.map(\.json) })
}

private func load(_ rows: Row...) throws(FoodTable.Failure) -> FoodTable {
  try FoodTable(data: file([rows]))
}

private func holdsTheRowRule(_ foods: [Food]) -> Bool {
  Set(foods.map { $0.name.lowercased() }).count == foods.count
    && Set(foods.map(\.id)).count == foods.count
    && foods.allSatisfy { food in
      food.energyPer100g <= Rules.mostEnergyPer100g && !food.serves.isEmpty
        && food.serves.allSatisfy { $0.tenthsOfAGram > 0 }
    }
}

/// One way to break the second of two good rows, and what it is refused for.
private let spoilings: [(FoodTable.Fault, @Sendable (inout Row) -> Void)] = [
  (.duplicateName, { $0.name = "TOAST" }),
  (.duplicateID, { $0.id = "F1" }),
  (.id, { $0.id = "" }),
  (.id, { $0.id = "F" }),
  (.id, { $0.id = "x2" }),
  (.id, { $0.id = "F2\u{202E}" }),
  (.id, { $0.id = "F2 " }),
  (.name, { $0.name = "" }),
  (.name, { $0.name = " Jam" }),
  (.name, { $0.name = "Jam\u{202E}" }),
  (.name, { $0.name = String(repeating: "a", count: Meal.longestName + 1) }),
  (.energy, { $0.kilojoules = -1 }),
  (.energy, { $0.kilojoules = Rules.mostEnergyPer100g.kilojoules + 1 }),
  (.noServes, { $0.serves = [] }),
  (.serve, { $0.serves.append(("none", 0)) }),
  (.serve, { $0.serves.append(("less", -1)) }),
  (.serve, { $0.serves.append(("too much", Rules.heaviestServeTenths + 1)) }),
  (.serve, { $0.serves.append(("", 10)) }),
  (.serve, { $0.serves.append(("two\nlines", 10)) }),
]

struct FoodTableRowTests {
  @Test func readsARowAsWritten() throws {
    let food = try #require(load(Row()).foods.first)
    #expect(food.id == "F1")
    #expect(food.name == "Toast")
    #expect(food.energyPer100g.kilojoules == 1000)
    #expect(food.usualServe == FoodServe(label: "1 slice", tenthsOfAGram: 270))
  }

  @Test(arguments: spoilings.indices)
  func refusesABadRow(index: Int) {
    let (fault, spoil) = spoilings[index]
    var second = Row(id: "F2", name: "Jam")
    spoil(&second)
    #expect(throws: FoodTable.Failure.refused(id: second.id, fault)) { try load(Row(), second) }
  }

  @Test(arguments: [
    "", "[", "{}", "[]", "[[]]", "[[1]]", #"[[["F1","Toast",1.5,[["a",1]]]]]"#,
    #"[[["F1","Toast",1,[["a",1]],2]]]"#, #"[[["F1","Toast",1,[["a",1,2]]]]]"#,
    #"[[["F1","Toast",1]]]"#,
  ])
  func refusesDataThatIsNoTable(text: String) {
    #expect(throws: FoodTable.Failure.damaged) { try FoodTable(data: Data(text.utf8)) }
  }

  @Test func saysWhenThereIsNoFile() {
    #expect(throws: FoodTable.Failure.missing) { try FoodTable(contentsOf: nil) }
    #expect(throws: FoodTable.Failure.missing) {
      try FoodTable(contentsOf: URL(filePath: "/no/such/foods.json"))
    }
  }

  @Test func keepsEveryGoodTable() throws {
    #expect(
      try checkProperty { random in
        var number = 0
        let groups = (0..<Int.random(in: 1...3, using: &random)).map { _ in
          (0..<Int.random(in: 1...4, using: &random)).map { _ in
            number += 1
            return Row.random(number, &random)
          }
        }
        let foods = try FoodTable(data: file(groups)).foods
        let rows = groups.flatMap { $0 }
        return foods.map(\.id) == rows.map(\.id) && foods.map(\.name) == rows.map(\.name)
          && foods.map(\.energyPer100g.kilojoules) == rows.map(\.kilojoules)
          && foods.map { $0.serves.map(\.tenthsOfAGram) } == rows.map { $0.serves.map(\.tenths) }
      })
  }

  @Test func refusesAnyOneSpoiledRowAmongGoodOnes() {
    #expect(
      checkProperty { random in
        var rows = (1...Int.random(in: 2...6, using: &random)).map { Row.random($0, &random) }
        rows[0].id = "F1"
        rows[0].name = "Toast"
        let index = Int.random(in: 1..<rows.count, using: &random)
        let (fault, spoil) = spoilings.randomElement(using: &random)!
        spoil(&rows[index])
        do throws(FoodTable.Failure) {
          _ = try FoodTable(data: file([rows]))
          return false
        } catch {
          return error == .refused(id: rows[index].id, fault)
        }
      })
  }

  @Test func damagedBytesNeverCrashAndNeverGetABadRowIn() {
    let good = [UInt8](file([[Row(), Row(id: "F2", name: "Jam")]]))
    let marks = [UInt8](#"[]{},:"-0123456789.eaT \"#.utf8)
    #expect(
      checkProperty { random in
        var bytes = good
        for _ in 0..<Int.random(in: 1...6, using: &random) where !bytes.isEmpty {
          let index = Int.random(in: bytes.indices, using: &random)
          switch Int.random(in: 0...3, using: &random) {
          case 0: bytes.remove(at: index)
          case 1: bytes.insert(marks.randomElement(using: &random)!, at: index)
          case 2: bytes[index] = .random(in: 0...255, using: &random)
          default: bytes.removeSubrange(index...)
          }
        }
        guard let table = try? FoodTable(data: Data(bytes)) else { return true }
        return holdsTheRowRule(table.foods)
      })
  }
}

struct BundledFoodTableTests {
  private let foods: [String: Food]

  init() throws {
    foods = Dictionary(uniqueKeysWithValues: try FoodTable.bundled().foods.map { ($0.id, $0) })
  }

  @Test func everyRowHoldsTheRowRule() {
    // 3,741 foods in the source, less the two above the energy limit.
    #expect(foods.count == 3739)
    #expect(holdsTheRowRule(Array(foods.values)))
  }

  @Test func everyNameMakesAMeal() throws {
    let clock = FixedClock(
      now: instant("2026-12-30T00:00:00Z"), timeZone: zone("Australia/Sydney"))
    for food in foods.values {
      #expect(
        try Meal(name: food.name, energy: .zero, clock: clock, type: .snack).name == food.name)
    }
  }

  @Test func tellsAnEverydayServeFromTheFallback() {
    let plain = foods.values.filter { !$0.hasEverydayServe }
    #expect(!plain.isEmpty && plain.count < foods.count)
    #expect(plain.allSatisfy { $0.usualServe.label == Food.fallbackServeLabel })
  }

  @Test func offersACupOfADrinkWithNoOtherServe() throws {
    let tea = try #require(foods.values.first { $0.name == "Tea, black" })
    #expect(
      tea.serves == [
        FoodServe(label: "1 cup (250 mL)", tenthsOfAGram: 2500),
        FoodServe(label: Food.fallbackServeLabel, tenthsOfAGram: 1000),
      ])
  }

  @Test func matchesTheSource() throws {
    let toast = try #require(foods["F001541"])
    #expect(toast.name == "Bread, white, toasted")
    #expect(toast.energyPer100g.kilojoules == 1241)
    #expect(toast.usualServe == FoodServe(label: "1 slice, regular", tenthsOfAGram: 270))
    #expect(toast.serves.last == FoodServe(label: "1 slice, thick", tenthsOfAGram: 380))
    let beer = try #require(foods["F000996"])
    #expect(beer.name == "Beer, high alcohol (5% v/v & above)")
    #expect(beer.energyPer100g.kilojoules == 174)
    #expect(beer.serves.contains(FoodServe(label: "1 can (375 mL)", tenthsOfAGram: 3784)))
    let unmeasured = try #require(foods["F000997"])
    #expect(unmeasured.serves == [FoodServe(label: Food.fallbackServeLabel, tenthsOfAGram: 1000)])
  }

  @Test func creditsTheSourceAsItsLicenceAsks() {
    #expect(
      FoodTable.credit
        == "Food data adapted from AUSNUT 2023, © Food Standards Australia New Zealand, CC BY 4.0. FSANZ does not endorse this app."
    )
    #expect(FoodTable.licence.absoluteString == "https://creativecommons.org/licenses/by/4.0/")
    #expect(
      FoodTable.source.absoluteString
        == "https://www.foodstandards.gov.au/science-data/food-nutrient-databases/ausnut/data-files"
    )
  }
}
