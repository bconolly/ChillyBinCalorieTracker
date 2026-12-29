/// An amount of food energy, held as whole kJ and never negative.
public struct Energy: Hashable, Comparable, Sendable {
  public let kilojoules: Int

  /// 1 Cal (food Calorie) is 4.184 kJ. Whole joules keep the arithmetic exact on every platform.
  private static let joulesPerCalorie = 4184
  /// Far above any real meal, so that a slipped finger is refused.
  private static let mostCaloriesPerMeal = 20_000

  public static let zero = Energy(whole: 0)
  public static let mostPerMeal = Energy(calories: mostCaloriesPerMeal)!

  private init(whole kilojoules: Int) {
    self.kilojoules = kilojoules
  }

  public init?(kilojoules: Int) {
    guard kilojoules >= 0 else { return nil }
    self.init(whole: kilojoules)
  }

  /// Rounded to the nearest kJ, which is fine enough for `calories` to give the same number back.
  public init?(calories: Int) {
    let (joules, overflow) = calories.multipliedReportingOverflow(by: Self.joulesPerCalorie)
    guard calories >= 0, !overflow, joules <= Int.max - 500 else { return nil }
    self.init(whole: (joules + 500) / 1000)
  }

  /// Reads Cal as typed. Only whole numbers, with thousands optionally grouped in threes by one
  /// kind of comma or space; anything that could mean two things is refused.
  public init?(typedCalories text: String) {
    let trimmed = text.unicodeScalars.drop(while: \.properties.isWhitespace)
      .reversed().drop(while: \.properties.isWhitespace).reversed()
    var calories = 0
    var digits = 0
    var separator: Unicode.Scalar?
    for scalar in trimmed {
      switch scalar {
      case "0"..."9":
        calories = calories * 10 + Int(scalar.value - 48)
        digits += 1
        // Stopping here also means a long run of digits cannot overflow.
        guard calories <= Self.mostCaloriesPerMeal else { return nil }
      case ",", " ", "\u{A0}", "\u{202F}":
        if let separator {
          guard scalar == separator, digits == 3 else { return nil }
        } else {
          guard (1...3).contains(digits), trimmed.first != "0" else { return nil }
          separator = scalar
        }
        digits = 0
      default:
        return nil
      }
    }
    guard digits > 0, separator == nil || digits == 3 else { return nil }
    self.init(calories: calories)
  }

  /// Whole Cal, halves rounded up. Split so that no amount overflows.
  public var calories: Int {
    let (whole, rest) = kilojoules.quotientAndRemainder(dividingBy: Self.joulesPerCalorie)
    return whole * 1000 + (rest * 1000 + Self.joulesPerCalorie / 2) / Self.joulesPerCalorie
  }

  /// Whole Cal with a comma between thousands, whatever the phone's region.
  public var caloriesText: String {
    var text = String(calories)
    for offset in stride(from: text.count - 3, to: 0, by: -3) {
      text.insert(",", at: text.index(text.startIndex, offsetBy: offset))
    }
    return text
  }

  /// Stops at the largest number rather than crashing.
  public static func + (left: Energy, right: Energy) -> Energy {
    let (sum, overflow) = left.kilojoules.addingReportingOverflow(right.kilojoules)
    return Energy(whole: overflow ? .max : sum)
  }

  public static func < (left: Energy, right: Energy) -> Bool {
    left.kilojoules < right.kilojoules
  }
}
