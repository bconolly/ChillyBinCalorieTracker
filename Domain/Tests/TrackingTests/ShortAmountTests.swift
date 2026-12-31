import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods

private func short(_ label: String, _ count: Int = 1) -> String {
  FoodServe(label: label, tenthsOfAGram: 300).shortText(count: count)
}

struct ShortAmountTests {
  @Test(arguments: [
    ("1 cup (250 mL)", 1, "1 cup"), ("1 cup (250 mL)", 2, "2 cups"),
    ("1 slice", 2, "2 slices"), ("1 slice, regular", 3, "3 slices"),
    ("1 piece, medium", 1, "1 piece"), ("1 egg", 2, "2 eggs"),
    ("1 sandwich", 2, "2 sandwiches"), ("1 tablespoon (20 mL)", 1, "1 tbsp"),
    ("1 tablespoon (20 mL)", 2, "2 tbsp"), ("1 teaspoon (5 mL)", 3, "3 tsp"),
    ("1 packet, single serve", 2, "2 packets"), ("1 takeaway serve, medium", 1, "1 takeaway serve"),
    ("1 potato, small", 4, "4 potatoes"), ("1 mandarin, medium", 2, "2 mandarins"),
    // Not to be shortened plainly, so said as it is.
    ("1 sourdough, slice", 1, "1 sourdough, slice"),
    ("1 bottle (600 mL)", 2, "2 × 1 bottle (600 mL)"), ("1 egg yolk", 1, "1 egg yolk"),
    ("100 g", 1, "100 g"), ("100 g", 3, "3 × 100 g"),
    // A slice of a cob is a slice, not a cob.
    ("1 cob, slice, regular", 2, "2 slices"), ("1 cob, slice, small", 1, "1 slice"),
    ("1 cob", 2, "2 cobs"),
    // Part of one, or another kind of thing, which the unit alone would not say.
    ("1 apricot, half", 1, "1 apricot, half"), ("1 pear, half", 2, "2 × 1 pear, half"),
    ("1 peach, half", 1, "1 peach, half"), ("1 cob, half loaf", 1, "1 cob, half loaf"),
    ("1 tomato, cherry, large", 1, "1 tomato, cherry, large"),
    ("1 sausage, cocktail", 2, "2 × 1 sausage, cocktail"),
    ("1 packet, dressing", 1, "1 packet, dressing"),
  ])
  func saysAServeShortly(label: String, count: Int, said: String) {
    #expect(short(label, count) == said)
  }

  @Test func isNeverEmptyNorLongerThanTheLabelForAnyServeInTheTable() {
    let serves = table.flatMap(\.serves)
    #expect(serves.count > 1000)
    for serve in Set(serves) {
      let one = serve.shortText(count: 1)
      #expect(!one.isEmpty && one.count <= serve.label.count, "\(serve.label): \(one)")
      // Of several, it is never longer than the amount said in full, which has the weight too.
      for count in [2, 20] {
        let several = serve.shortText(count: count)
        #expect(!several.isEmpty && several.count <= "\(count) × \(serve.text)".count)
      }
    }
  }

  @Test func saysAWeightAsItsWeightAndServesShortly() throws {
    let food = try #require(table.first { $0.id == "F007661" })
    #expect(try Portion(of: food, .serves(food.usualServe, count: 2)).shortAmountText == "2 cups")
    #expect(try Portion(of: food, .grams(250)).shortAmountText == "250 g")
  }
}
