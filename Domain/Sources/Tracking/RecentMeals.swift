import Foundation

extension TrackerData {
  /// The latest of the different meals logged, newest first, to be logged again. Two meals are
  /// the same when their foods' names match one for one, ignoring letter case and outer space,
  /// and their energies read the same in the unit shown. A row shows their names in one line, so
  /// two meals that join alike, such as "Toast and Jam" and Toast with Jam, can look the same and
  /// are both listed, as logging them again gives different foods. The one listed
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
  /// what was typed. Foods kept are the person's own saved ones, so they are not checked as new
  /// ones are, and one that could not be entered now can still be logged again.
  public func meal(clock: some Clock, logged: Set<MealType>) throws(TypedMeal.Problems) -> Meal {
    let foods = try typed.foods(over: meal)
    return try TypedMeal.made { () throws(Meal.FoodsRefusal) in
      try Meal(
        id: typed.id, type: .usual(on: clock, logged: logged), foods: foods, clock: clock)
    }
  }
}
