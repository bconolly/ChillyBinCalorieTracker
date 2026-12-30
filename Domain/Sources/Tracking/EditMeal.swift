/// A saved meal being changed: the typing form, filled in with what is saved. The meal keeps its
/// id, type, day and time logged.
public struct EditMeal: Sendable {
  public let meal: Meal
  public var typed: TypedMeal

  public init(_ meal: Meal, unit: EnergyUnit = .calories) {
    self.meal = meal
    typed = TypedMeal(filledWith: meal, unit: unit)
  }

  /// The meal as the form now has it, checked like a typed one. Left as it was filled in, it is
  /// the meal as it was, with all its foods. Typed over, it is one food of what was typed.
  public func changed() throws(TypedMeal.Problems) -> Meal {
    if typed.isLeft(as: meal.name, meal.energy) { return meal }
    return try typed.checked { (name, read) throws(Meal.Refusal) in
      try Meal(
        id: meal.id, name: name, energy: typed.energy(read, over: meal.energy), day: meal.day,
        loggedAt: meal.loggedAt, type: meal.type)
    }
  }
}

extension Optional where Wrapped: Identifiable {
  /// For what a screen or sheet is open on: closes it only if it is still `opened`, so that one
  /// finishing late does not close another.
  public mutating func close(_ opened: Wrapped) {
    if self?.id == opened.id { self = nil }
  }
}
