import Foundation

/// A meal as typed, before it is checked. The id is fixed when the form opens, so that saving the
/// same form twice saves one meal.
public struct TypedMeal: Sendable {
  public enum EnergyProblem: Equatable, Sendable {
    case missing, notAllowed
  }

  public struct Problems: Error, Equatable {
    public let name: Meal.Refusal?
    public let energy: EnergyProblem?

    public init(name: Meal.Refusal?, energy: EnergyProblem?) {
      self.name = name
      self.energy = energy
    }
  }

  public let id = UUID()
  public var name = ""
  public var energy = ""
  /// Fixed when the form opens, so that what was typed is never read as the other unit.
  public let unit: EnergyUnit

  public init(unit: EnergyUnit = .calories) {
    self.unit = unit
  }

  public func meal(clock: some Clock) throws(Problems) -> Meal {
    try checked { (name, energy) throws(Meal.Refusal) in
      try Meal(id: id, name: name, energy: energy, clock: clock)
    }
  }

  /// Checks both fields, so that everything wrong is said at once. `make` builds the meal from
  /// what was typed.
  func checked(_ make: (String, Energy) throws(Meal.Refusal) -> Meal) throws(Problems) -> Meal {
    let read = Energy(typed: energy, in: unit)
    var problem: EnergyProblem?
    if energy.allSatisfy(\.isWhitespace) {
      problem = .missing
    } else if read == nil {
      problem = .notAllowed
    }
    do {
      // With no usable energy, the meal is still made to find what is wrong with the name.
      let meal = try make(name, read ?? .zero)
      if problem == nil { return meal }
    } catch {
      throw Problems(name: error, energy: problem)
    }
    throw Problems(name: nil, energy: problem)
  }
}
