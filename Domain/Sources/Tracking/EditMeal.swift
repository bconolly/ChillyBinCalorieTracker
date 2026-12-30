/// A saved meal being changed: the typing form, filled in with what is saved. The meal keeps its
/// id, day and time logged.
public struct EditMeal: Sendable {
  public let meal: Meal
  public var typed: TypedMeal

  public init(_ meal: Meal, unit: EnergyUnit = .calories) {
    self.meal = meal
    typed = TypedMeal(unit: unit)
    typed.name = meal.name
    typed.energy = String(meal.energy.figure(in: unit))
  }

  /// The meal as the form now has it, checked like a typed one.
  public func changed() throws(TypedMeal.Problems) -> Meal {
    try typed.checked { (name, read) throws(Meal.Refusal) in
      // A figure is rounded when shown, so one left as it was keeps what is stored.
      let isSameFigure = read.figure(in: typed.unit) == meal.energy.figure(in: typed.unit)
      return try Meal(
        id: meal.id, name: name, energy: isSameFigure ? meal.energy : read, day: meal.day,
        loggedAt: meal.loggedAt)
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
