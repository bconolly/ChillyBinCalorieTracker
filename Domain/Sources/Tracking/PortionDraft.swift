import Foundation

/// What is chosen on a food's serve screen.
public struct PortionDraft: Sendable {
  public enum Choice: Hashable, Sendable {
    case serve(FoodServe)
    case grams
  }

  public enum Problem: Error, Equatable {
    case noGrams
    case refused(Portion.Refusal)
  }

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

  /// As a portion already is, for it to be changed.
  public init(_ portion: Portion) {
    self.init(portion.food)
    switch portion.amount {
    case .serves(let serve, let count):
      choice = .serve(serve)
      self.count = count
    case .grams(let weight):
      choice = .grams
      grams = String(weight)
    }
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
