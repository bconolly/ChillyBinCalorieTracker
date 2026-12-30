import Foundation

/// A meal as typed, before it is checked. The id is fixed when the form opens, so that saving the
/// same form twice saves one meal.
public struct TypedMeal: Sendable {
  public enum CaloriesProblem: Equatable, Sendable {
    case missing, notAllowed
  }

  public struct Problems: Error, Equatable {
    public let name: Meal.Refusal?
    public let calories: CaloriesProblem?

    public init(name: Meal.Refusal?, calories: CaloriesProblem?) {
      self.name = name
      self.calories = calories
    }
  }

  public let id = UUID()
  public var name = ""
  public var calories = ""

  public init() {}

  /// Checks both fields, so that everything wrong is said at once.
  public func meal(clock: some Clock) throws(Problems) -> Meal {
    var energy = Energy(typedCalories: calories)
    var caloriesProblem: CaloriesProblem?
    if calories.allSatisfy(\.isWhitespace) {
      caloriesProblem = .missing
    } else if energy.map({ $0 > .mostPerMeal }) ?? true {
      caloriesProblem = .notAllowed
      energy = nil
    }
    do {
      // With no usable energy, the meal is still made to find what is wrong with the name.
      let meal = try Meal(id: id, name: name, energy: energy ?? .zero, clock: clock)
      if caloriesProblem == nil { return meal }
    } catch {
      throw Problems(name: error, calories: caloriesProblem)
    }
    throw Problems(name: nil, calories: caloriesProblem)
  }
}
