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

  /// Checks both fields, so that everything wrong is said at once.
  public func meal(clock: some Clock) throws(Problems) -> Meal {
    let read = Energy(typed: energy, in: unit)
    var problem: EnergyProblem?
    if energy.allSatisfy(\.isWhitespace) {
      problem = .missing
    } else if read == nil {
      problem = .notAllowed
    }
    do {
      // With no usable energy, the meal is still made to find what is wrong with the name.
      let meal = try Meal(id: id, name: name, energy: read ?? .zero, clock: clock)
      if problem == nil { return meal }
    } catch {
      throw Problems(name: error, energy: problem)
    }
    throw Problems(name: nil, energy: problem)
  }
}
