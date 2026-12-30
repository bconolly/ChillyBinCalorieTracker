/// An adult's age in whole years.
public struct Age: Hashable, Sendable {
  public let years: Int

  public init?(years: Int) {
    guard Rules.ages.contains(years) else { return nil }
    self.years = years
  }
}

public struct Height: Hashable, Sendable {
  public let centimetres: Double

  /// A range never contains a number that is not one, so that is refused too.
  public init?(centimetres: Double) {
    guard Rules.heights.contains(centimetres) else { return nil }
    self.centimetres = centimetres
  }
}

public struct Weight: Hashable, Sendable {
  public let kilograms: Double

  public init?(kilograms: Double) {
    guard Rules.weights.contains(kilograms) else { return nil }
    self.kilograms = kilograms
  }
}

/// Saved by these names, so they stay as they are.
public enum Gender: String, CaseIterable, Sendable {
  case male, female, preferNotToSay
}

/// Named for NHMRC's descriptions, from the least active to the most. Saved by these names.
public enum ActivityLevel: String, CaseIterable, Sendable {
  case mostlySitting, someWalkingAndStanding, mostlyOnFoot, heavyWorkOrVeryActive

  /// What the resting figure is multiplied by, for showing beside the level's name.
  public var multiplier: Double { Rules.activityTenths(for: self) / 10 }
}

public enum GoalDirection: Sendable {
  case lose, gain
}

/// What a suggestion is worked out from.
public struct Profile: Hashable, Sendable {
  public var age: Age
  public var height: Height
  public var gender: Gender
  public var weight: Weight
  public var activity: ActivityLevel

  public init(age: Age, height: Height, gender: Gender, weight: Weight, activity: ActivityLevel) {
    self.age = age
    self.height = height
    self.gender = gender
    self.weight = weight
    self.activity = activity
  }
}

public struct TargetSuggestion: Hashable, Sendable {
  public let target: Energy
  /// The estimate of what the person uses in a day, before anything is taken off or added.
  public let maintenance: Energy
  /// The formula gave less than the lowest target. For someone small or older the target may then
  /// take little or nothing off `maintenance`, or even be above it, which has to be said.
  public let raisedToMinimum: Bool
}

public enum TargetCalculator {
  /// Mifflin-St Jeor times the activity level. Nil when the person has not given a gender, as the
  /// formula needs one.
  public static func suggestion(for profile: Profile, to direction: GoalDirection)
    -> TargetSuggestion?
  {
    let genderTerm: Double
    switch profile.gender {
    case .male: genderTerm = 5
    case .female: genderTerm = -161
    case .preferNotToSay: return nil
    }
    let resting =
      10 * profile.weight.kilograms + 6.25 * profile.height.centimetres
      - 5 * Double(profile.age.years) + genderTerm
    let maintenance = resting * Rules.activityTenths(for: profile.activity) / 10
    let change =
      switch direction {
      case .lose: -Rules.caloriesOffToLose
      case .gain: Rules.caloriesExtraToGain
      }
    let step = Rules.targetStepCalories
    let rounded = ((maintenance + change) / step).rounded() * step
    let lowest = Double(Rules.lowestTarget.calories)
    // Both fit, as every input is held within its range.
    return TargetSuggestion(
      target: Energy(calories: Int(max(rounded, lowest)))!,
      maintenance: Energy(calories: Int(maintenance.rounded()))!,
      raisedToMinimum: rounded < lowest)
  }
}
