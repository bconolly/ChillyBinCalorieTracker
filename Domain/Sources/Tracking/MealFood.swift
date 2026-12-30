/// One food of a meal, with its name, amount and energy fixed as they were when it was added.
public struct MealFood: Hashable, Sendable {
  public enum Refusal: Error, Equatable {
    case name(Meal.Refusal)
    case amountTooLong, amountNotPlain, tooMuchEnergy
  }

  public let name: String
  /// In words, for example "2 × 1 slice, 30 g". Empty when no amount was given.
  public let amount: String
  public let energy: Energy

  public init(name: String, amount: String = "", energy: Energy) throws(Refusal) {
    guard energy.fitsAMeal else { throw .tooMuchEnergy }
    do {
      self.name = try Meal.checked(name)
    } catch {
      throw .name(error)
    }
    self.amount = try Self.checked(amount: amount)
    self.energy = energy
  }

  /// For a food read back from a store, held to outer limits only, like `Meal.saved`. Nil for
  /// one that is damaged.
  public static func saved(name: String, amount: String, energy: Energy) -> MealFood? {
    guard !name.allSatisfy(\.isWhitespace),
      name.unicodeScalars.count <= Meal.mostSavedNameScalars,
      amount.unicodeScalars.count <= Meal.mostSavedNameScalars,
      energy.kilojoules <= Meal.mostSavedKilojoules
    else { return nil }
    return MealFood(unchecked: name, amount: amount, energy: energy)
  }

  init(unchecked name: String, amount: String, energy: Energy) {
    self.name = name
    self.amount = amount
    self.energy = energy
  }

  /// Held to the rule for names, as it is shown beside one, but it may be empty.
  private static func checked(amount: String) throws(Refusal) -> String {
    if amount.allSatisfy(\.isWhitespace) { return "" }
    do {
      return try Meal.checked(amount, longest: Rules.longestAmount)
    } catch {
      throw error == .nameTooLong ? .amountTooLong : .amountNotPlain
    }
  }
}
