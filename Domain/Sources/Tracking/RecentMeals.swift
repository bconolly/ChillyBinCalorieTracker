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
