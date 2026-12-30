import Foundation

extension TrackerData {
  /// The latest of the different meals logged, newest first, to be logged again. Two meals are
  /// the same when their names match, ignoring letter case and outer space, and their energies
  /// read the same in the unit shown, so that no two rows of a list look alike. The one listed
  /// is the one logged last. All that is saved is looked through, and a meal that cannot be read
  /// is not among it.
  public var recentMeals: [Meal] {
    struct Look: Hashable {
      let name: String
      let figure: Int
    }
    var seen: Set<Look> = []
    var different: [Meal] = []
    // `meals` is oldest first, with one order for those of the same instant.
    for meal in meals.reversed() where different.count < Rules.recentMealsShown {
      let name = meal.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      if seen.insert(Look(name: name, figure: meal.energy.figure(in: shownUnit))).inserted {
        different.append(meal)
      }
    }
    return different
  }
}

/// A meal logged before, filled in to be checked and logged again as a meal of now.
public struct MealAgain: Sendable {
  private let meal: Meal
  public var typed: TypedMeal

  public init(_ meal: Meal, unit: EnergyUnit) {
    self.meal = meal
    typed = TypedMeal(filledWith: meal, unit: unit)
  }

  public func meal(clock: some Clock) throws(TypedMeal.Problems) -> Meal {
    try typed.checked { (name, read) throws(Meal.Refusal) in
      try Meal(
        id: typed.id, name: name, energy: typed.energy(read, over: meal.energy), clock: clock,
        type: .usual(on: clock))
    }
  }
}
