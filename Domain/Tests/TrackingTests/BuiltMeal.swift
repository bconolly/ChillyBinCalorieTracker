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

/// A food of a meal changed on its own screen: the form filled in with it, typed over, and put
/// back.
func retype(
  _ builder: inout MealBuilder, at index: Int = 0, unit: EnergyUnit = .calories,
  _ edit: (inout TypedMeal) -> Void = { _ in }
) throws {
  let item = builder.items[index]
  var form = TypedMeal(filledWith: item.food, unit: unit)
  edit(&form)
  try builder.change(item.id, to: form.food(over: item.food))
}
