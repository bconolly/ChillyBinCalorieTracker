import Foundation

/// A food as typed, before it is checked.
public struct TypedMeal: Sendable {
  public enum EnergyProblem: Error, Equatable, Sendable {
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

  public var name = ""
  public var energy = ""
  /// Fixed when the form opens, so that what was typed is never read as the other unit.
  public let unit: EnergyUnit

  public init(unit: EnergyUnit = .calories) {
    self.unit = unit
  }

  /// The form filled in with a food of a meal.
  public init(filledWith food: MealFood, unit: EnergyUnit) {
    self.init(name: food.name, energy: food.energy, unit: unit)
  }

  private init(name: String, energy: Energy, unit: EnergyUnit) {
    self.init(unit: unit)
    self.name = name
    self.energy = String(energy.figure(in: unit))
  }

  /// Whether the fields still read as they were filled in from these.
  public func isLeft(as name: String, _ energy: Energy) -> Bool {
    self.name == name && self.energy == String(energy.figure(in: unit))
  }

  /// The form as one food of a meal. Over `old`, the food the form was filled with, what was left
  /// as shown keeps what is stored.
  public func food(over old: MealFood? = nil) throws(Problems) -> MealFood {
    if let old, isLeft(as: old.name, old.energy) { return old }
    return try checked { (name, read) throws(Meal.Refusal) in
      let kept = old.map { read.keeping($0.energy, shownIn: unit) } ?? read
      let food = try MealFood(named: name, energy: kept)
      // The words for an amount no longer go with another figure.
      guard let old, kept == old.energy else { return food }
      return MealFood(unchecked: food.name, amount: old.amount, energy: kept)
    }
  }

  /// An energy figure as typed, or what is wrong with it.
  static func read(_ text: String, in unit: EnergyUnit) throws(EnergyProblem) -> Energy {
    if let read = Energy(typed: text, in: unit) { return read }
    throw text.allSatisfy(\.isWhitespace) ? .missing : .notAllowed
  }

  /// Checks both fields, so that everything wrong is said at once. `make` builds the food from
  /// what was typed.
  func checked<Made>(_ make: (String, Energy) throws(Meal.Refusal) -> Made) throws(Problems) -> Made
  {
    var read: Energy?
    var problem: EnergyProblem?
    do {
      read = try Self.read(energy, in: unit)
    } catch {
      problem = error
    }
    do {
      // With no usable energy, it is still made to find what is wrong with the name.
      let made = try make(name, read ?? .zero)
      if problem == nil { return made }
    } catch {
      throw Problems(name: error, energy: problem)
    }
    throw Problems(name: nil, energy: problem)
  }
}
