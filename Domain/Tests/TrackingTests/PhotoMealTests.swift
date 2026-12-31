import Testing

@testable import Tracking

private let cup = FoodServe(label: "1 cup", tenthsOfAGram: 1900)

private func food(_ name: String, per100: Int = 660, serves: [FoodServe] = [cup]) -> Food {
  Food(id: name, name: name, energyPer100g: kilojoules(per100), serves: serves)
}

private let rice = food("Rice")
private let oil = food(
  "Oil", per100: 3700, serves: [FoodServe(label: "1 cup", tenthsOfAGram: 2300)])
private let loose = food("Loose", serves: [FoodServe(label: "100 g", tenthsOfAGram: 1000)])

struct FirstPortionTests {
  @Test(arguments: [
    (190, "1 cup, 190 g"), (159, "1 cup, 190 g"), (237, "1 cup, 190 g"), (158, "160 g"),
    (238, "240 g"), (380, "2 × 1 cup, 190 g"), (95, "100 g"), (1, "10 g"), (4, "10 g"),
    (15, "20 g"), (2000, "11 × 1 cup, 190 g"),
  ])
  func isWholeServesWithinAFifthOrElseAWeight(grams: Int, text: String) {
    #expect(Portion.first(of: rice, grams: grams).amountText == text)
  }

  @Test func isAWeightWhereTheFoodHasNoUsualServe() {
    #expect(Portion.first(of: loose, grams: 104).amountText == "100 g")
    #expect(Portion.first(of: loose, grams: 104).amount == .grams(100))
  }

  @Test func isAWeightWhereWholeServesWouldBeMoreThanAMeal() {
    #expect(Portion.first(of: oil, grams: 2000).amount == .serves(oil.usualServe, count: 9))
    // One drum is within a fifth of the weight, and alone is more than a meal can have.
    let drum = food(
      "Drum", per100: 3700, serves: [FoodServe(label: "1 drum", tenthsOfAGram: 23_500)])
    #expect(Portion.first(of: drum, grams: 2000).amount == .grams(2000))
  }
}
