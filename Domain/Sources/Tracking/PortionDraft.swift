import Foundation

/// What is chosen on a food's serve screen. The id is fixed when the screen opens, so that saving
/// twice saves one meal.
public struct PortionDraft: Sendable {
  public enum Choice: Hashable, Sendable {
    case serve(FoodServe)
    case grams
  }

  public enum Problem: Error, Equatable {
    case noGrams
    case refused(Portion.Refusal)
  }

  public let id = UUID()
  public let food: Food
  public var choice: Choice
  /// How many of the chosen serve.
  public var count = 1
  /// The weight as typed.
  public var grams = ""

  public init(_ food: Food) {
    self.food = food
    choice = .serve(food.usualServe)
  }

  /// What would be saved.
  public func portion() throws(Problem) -> Portion {
    let amount: Portion.Amount
    switch choice {
    case .serve(let serve):
      amount = .serves(serve, count: count)
    case .grams:
      guard !grams.allSatisfy(\.isWhitespace) else { throw .noGrams }
      guard let typed = Portion.grams(typed: grams) else { throw .refused(.grams) }
      amount = .grams(typed)
    }
    do {
      return try Portion(of: food, amount)
    } catch {
      throw .refused(error)
    }
  }
}
