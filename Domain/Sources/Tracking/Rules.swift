/// Every tunable number of the tracking rules. None of them is medical advice.
public enum Rules {
  /// Only adults set goals. The upper ends here and below are outer limits that no real adult is
  /// likely to pass, so that they catch a slip without turning anyone away.
  public static let ages = 18...120
  /// In centimetres. Low enough for adults of very short stature.
  public static let heights = 90.0...250.0
  /// In kilograms.
  public static let weights = 25.0...350.0

  /// No target is suggested or saved below this, however it was reached.
  public static let lowestTarget = Energy(calories: 1200)!

  static let caloriesOffToLose = 500.0
  static let caloriesExtraToGain = 300.0
  static let targetStepCalories = 50.0

  /// NHMRC's activity levels.
  static func multiplier(for activity: ActivityLevel) -> Double {
    switch activity {
    case .mostlySitting: 1.4
    case .someWalkingAndStanding: 1.6
    case .mostlyOnFoot: 1.8
    case .heavyWorkOrVeryActive: 2.0
    }
  }
}
