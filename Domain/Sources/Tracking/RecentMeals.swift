import Foundation

extension TrackerData {
  /// The latest of the different meals logged, newest first, to be logged again. Two meals are
  /// the same when their foods' names match one for one, ignoring letter case and outer space,
  /// and their energies read the same in the unit shown, as those are what a row shows, so that
  /// no two rows of a list look alike. The one listed
  /// is the one logged last. All that is saved is looked through, and a meal that cannot be read
  /// is not among it.
  public var recentMeals: [Meal] {
    struct Look: Hashable {
      let foods: [String]
      let figure: Int
    }
    var seen: Set<Look> = []
    var different: [Meal] = []
    // `meals` is oldest first, with one order for those of the same instant.
    for meal in meals.reversed() where different.count < Rules.recentMealsShown {
      let foods = meal.foods.map {
        $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      }
      if seen.insert(Look(foods: foods, figure: meal.energy.figure(in: shownUnit))).inserted {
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

  /// Left as it was filled in, the meal keeps every food as it was. Typed over, it is one food of
  /// what was typed.
  public func meal(clock: some Clock) throws(TypedMeal.Problems) -> Meal {
    if typed.isLeft(as: meal.name, meal.energy) {
      do {
        return try Meal(id: typed.id, type: .usual(on: clock), foods: meal.foods, clock: clock)
      } catch {
        let refusal: Meal.Refusal = error == .noTime ? .noTime : .tooMuchEnergy
        throw TypedMeal.Problems(name: refusal, energy: nil)
      }
    }
    return try typed.checked { (name, read) throws(Meal.Refusal) in
      try Meal(
        id: typed.id, name: name, energy: typed.energy(read, over: meal.energy), clock: clock,
        type: .usual(on: clock))
    }
  }
}
