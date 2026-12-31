import Foundation
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods

struct EverydayFoodsTests {
  @Test func everyLineIsReadAndNamesAFoodOfTheTable() throws {
    let names = Dictionary(uniqueKeysWithValues: table.map { ($0.id, $0.name) })
    let lines = EverydayFoods.text.split(separator: "\n")
      .filter { !$0.hasPrefix("#") }
    #expect(EverydayFoods.bundled.count == lines.count)
    #expect(EverydayFoods.bundled.count > 200)
    for listed in EverydayFoods.bundled {
      // So that new data cannot quietly change what a name is matched to.
      #expect(names[listed.id] == listed.foodName, "\(listed.name)")
    }
  }
}
