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

  /// The form filled in with a saved meal.
  init(filledWith meal: Meal, unit: EnergyUnit) {
    self.init(name: meal.name, energy: meal.energy, unit: unit)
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
  func isLeft(as name: String, _ energy: Energy) -> Bool {
    self.name == name && self.energy == String(energy.figure(in: unit))
  }

  /// What to store when a form filled in from `old` reads as `read`. A figure is rounded when
  /// shown, so one left as it was keeps what is stored.
  func energy(_ read: Energy, over old: Energy) -> Energy {
    read.figure(in: unit) == old.figure(in: unit) ? old : read
  }

  /// `logged` is the types already logged today.
  public func meal(clock: some Clock, logged: Set<MealType>) throws(Problems) -> Meal {
    try checked { (name, energy) throws(Meal.Refusal) in
      try Meal(
        id: id, name: name, energy: energy, clock: clock,
        type: .usual(on: clock, logged: logged))
    }
  }

  /// The form as one food of a meal. Over `old`, the food the form was filled with, what was left
  /// as shown keeps what is stored.
  public func food(over old: MealFood? = nil) throws(Problems) -> MealFood {
    if let old, isLeft(as: old.name, old.energy) { return old }
    return try checked { (name, read) throws(Meal.Refusal) in
      let kept = old.map { energy(read, over: $0.energy) } ?? read
      let food = try MealFood(named: name, energy: kept)
      // The words for an amount no longer go with another figure.
      guard let old, kept == old.energy else { return food }
      return MealFood(unchecked: food.name, amount: old.amount, energy: kept)
    }
  }

  /// The foods the form gives when it was filled in from `meal`: all of them if it was left as it
  /// was, or else one food of what was typed, over the meal's own if it had just one.
  func foods(over meal: Meal) throws(Problems) -> [MealFood] {
    if isLeft(as: meal.name, meal.energy) { return meal.foods }
    return [try food(over: meal.foods.count == 1 ? meal.foods[0] : nil)]
  }

  /// The meal `make` puts together from foods, with a refusal told as the form tells its own.
  static func made(_ make: () throws(Meal.FoodsRefusal) -> Meal) throws(Problems) -> Meal {
    do {
      return try make()
    } catch {
      let refusal: Meal.Refusal =
        switch error {
        case .noFoods: .noName
        case .tooManyFoods: .tooManyFoods
        case .tooMuchEnergy: .tooMuchEnergy
        case .noTime: .noTime
        }
      throw Problems(name: refusal, energy: nil)
    }
  }

  /// Checks both fields, so that everything wrong is said at once. `make` builds a meal or a food
  /// from what was typed.
  func checked<Made>(_ make: (String, Energy) throws(Meal.Refusal) -> Made) throws(Problems) -> Made
  {
    let read = Energy(typed: energy, in: unit)
    var problem: EnergyProblem?
    if energy.allSatisfy(\.isWhitespace) {
      problem = .missing
    } else if read == nil {
      problem = .notAllowed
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
