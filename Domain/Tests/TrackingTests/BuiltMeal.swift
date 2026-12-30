import Tracking

/// A meal of these foods as the screens put one together.
func built(_ foods: [MealFood], clock: some Clock, logged: Set<MealType> = []) throws -> Meal {
  var builder = MealBuilder(clock: clock, logged: logged)
  try builder.add(foods)
  return try builder.meal(clock: clock)
}

/// A meal of the one food typed into a form.
func built(_ form: TypedMeal, clock: some Clock, logged: Set<MealType> = []) throws -> Meal {
  try built([form.food()], clock: clock, logged: logged)
}
