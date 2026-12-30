import Foundation
import TestSupport
import Testing

@testable import Tracking

struct FoodMakerTests {
  @Test func aTypedFormMakesAFood() throws {
    var typed = TypedMeal(unit: .kilojoules)
    typed.name = " Jam "
    typed.energy = "900"
    #expect(try typed.food() == MealFood(name: "Jam", energy: kilojoules(900)))
    typed.name = ""
    typed.energy = ""
    #expect(throws: TypedMeal.Problems(name: .noName, energy: .missing)) { try typed.food() }
  }

  /// 800 kJ shows as 191 Cal, which reads back as 799 kJ.
  @Test func aFigureLeftAsShownKeepsTheStoredEnergyAndAmount() throws {
    let old = try MealFood(name: "Toast", amount: "2 slices", energy: kilojoules(800))
    var typed = TypedMeal(filledWith: old, unit: .calories)
    #expect((typed.name, typed.energy) == ("Toast", "191"))
    #expect(try typed.food(over: old) == old)
    typed.name = "Rye toast"
    #expect(
      try typed.food(over: old)
        == MealFood(name: "Rye toast", amount: "2 slices", energy: kilojoules(800)))
    // The words for the amount no longer go with another figure.
    typed.energy = "300"
    #expect(try typed.food(over: old) == MealFood(name: "Rye toast", energy: kilojoules(1255)))
  }

  @Test func aFoodPastTodaysLimitsStaysAsItIsWhenUntouched() throws {
    let long = String(repeating: "a", count: 300)
    let old = try #require(MealFood.saved(name: long, amount: "", energy: kilojoules(100_000)))
    #expect(try TypedMeal(filledWith: old, unit: .calories).food(over: old) == old)
  }

  @Test(arguments: [(1, "1 slice, 30 g"), (2, "2 × 1 slice, 30 g")])
  func aPortionOfServesSaysItsAmount(count: Int, amount: String) throws {
    var draft = PortionDraft(toastBread)
    draft.count = count
    let made = try draft.portion().mealFood()
    #expect((made.name, made.amount) == ("Toast, white bread", amount))
    #expect(made.energy.kilojoules == 300 * count)
  }

  @Test func aPortionWeighedSaysItsGrams() throws {
    let made = try Portion(of: toastBread, .grams(150)).mealFood()
    #expect((made.amount, made.energy.kilojoules) == ("150 g", 1500))
  }
}

private let toastBread = Food(
  id: "F1", name: "Toast, white bread", energyPer100g: Energy(kilojoules: 1000)!,
  serves: [FoodServe(label: "1 slice", tenthsOfAGram: 300)])
