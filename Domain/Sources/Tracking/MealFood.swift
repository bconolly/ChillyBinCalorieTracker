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
    let named: MealFood
    do {
      named = try MealFood(named: name, energy: energy)
    } catch {
      throw error == .tooMuchEnergy ? .tooMuchEnergy : .name(error)
    }
    self.init(unchecked: named.name, amount: try Self.checked(amount: amount), energy: energy)
  }

  /// A food with no amount, refused for the reasons a meal of that one food is.
  init(named name: String, energy: Energy) throws(Meal.Refusal) {
    guard energy.fitsAMeal else { throw .tooMuchEnergy }
    self.init(unchecked: try Meal.checked(name), amount: "", energy: energy)
  }

  /// For a food read back from a store, held to outer limits only, like `Meal.saved`. Nil for
  /// one that is damaged.
  public static func saved(name: String, amount: String, energy: Energy) -> MealFood? {
    guard Meal.isSoundName(name),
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
    if Meal.isBlank(amount) { return "" }
    do {
      return try Meal.checked(amount, longest: Rules.longestAmount)
    } catch {
      throw error == .nameTooLong ? .amountTooLong : .amountNotPlain
    }
  }
}

extension Sequence<MealFood> {
  /// The sum of the foods' energies.
  var energy: Energy {
    reduce(.zero) { $0 + $1.energy }
  }

  /// The foods' names in one line, to be shown and read out. Food names have commas of their
  /// own, so three or more are parted by semicolons: "A; B and C".
  var listedNames: String {
    let names = map(\.name)
    guard names.count > 1, let last = names.last else { return names.first ?? "" }
    return "\(names.dropLast().joined(separator: "; ")) and \(last)"
  }
}
