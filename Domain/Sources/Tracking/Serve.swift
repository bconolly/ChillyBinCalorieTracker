import Foundation

/// An amount of one food, with its weight and energy. A portion that exists can be saved.
public struct Portion: Hashable, Sendable {
  public enum Amount: Hashable, Sendable {
    case serves(FoodServe, count: Int)
    case grams(Int)
  }

  public enum Refusal: Error, Equatable {
    case notItsServe, serveCount, grams, tooMuchEnergy
  }

  public let food: Food
  public let amount: Amount
  public let tenthsOfAGram: Int
  public let energy: Energy

  public init(of food: Food, _ amount: Amount) throws(Refusal) {
    switch amount {
    case .serves(let serve, let count):
      guard food.serves.contains(serve) else { throw .notItsServe }
      guard Rules.serveCounts.contains(count) else { throw .serveCount }
      tenthsOfAGram = serve.tenthsOfAGram * count
    case .grams(let grams):
      guard Rules.grams.contains(grams) else { throw .grams }
      tenthsOfAGram = grams * 10
    }
    // kJ per 100 g times tenths of a gram is in thousandths of a kJ. Rounded once, halves up.
    let kilojoules = (food.energyPer100g.kilojoules * tenthsOfAGram + 500) / 1000
    guard let energy = Energy(kilojoules: kilojoules), energy.fitsAMeal else {
      throw .tooMuchEnergy
    }
    self.food = food
    self.amount = amount
    self.energy = energy
  }

  /// For example "2 × 1 slice, 30 g", or "150 g" for a weighed one.
  public var amountText: String {
    switch amount {
    case .serves(let serve, let count): count == 1 ? serve.text : "\(count) × \(serve.text)"
    case .grams: tenthsOfAGram.tenthGramsText
    }
  }

  /// This portion as one food of a meal.
  public func mealFood() throws(MealFood.Refusal) -> MealFood {
    try MealFood(name: food.name, amount: amountText, energy: energy)
  }

  /// Reads a weight in grams as typed.
  public static func grams(typed text: String) -> Int? {
    guard let grams = Int(typed: text, atMost: Rules.grams.upperBound), Rules.grams.contains(grams)
    else { return nil }
    return grams
  }

  /// The id is fixed by the screen when it opens, so that saving twice saves one meal.
  /// `logged` is the types already logged today.
  public func meal(id: UUID = UUID(), clock: some Clock, logged: Set<MealType>)
    throws(Meal.Refusal) -> Meal
  {
    try Meal(
      id: id, name: food.name, energy: energy, clock: clock,
      type: .usual(on: clock, logged: logged))
  }
}
