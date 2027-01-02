/// The unit energy is shown and typed in. What is stored is the same in both.
public enum EnergyUnit: String, CaseIterable, Sendable {
  /// Saved by these names, so they stay as they are.
  case calories = "Cal"
  case kilojoules = "kJ"

  public var symbol: String { rawValue }

  /// In full, for a label or to be read out.
  public var name: String {
    switch self {
    case .calories: "Calories"
    case .kilojoules: "Kilojoules"
    }
  }
}

/// An amount of food energy, held as whole kJ and never negative.
public struct Energy: Hashable, Comparable, Sendable {
  public let kilojoules: Int

  /// 1 Cal (food Calorie) is 4.184 kJ. Whole joules keep the arithmetic exact on every platform.
  private static let joulesPerCalorie = 4184
  /// Far above any real meal, so that a slipped finger is refused.
  private static let mostCaloriesPerMeal = 20_000

  public static let zero = Energy(whole: 0)
  public static let mostPerMeal = Energy(calories: mostCaloriesPerMeal)!

  /// Whether it is no more than one meal can have.
  var fitsAMeal: Bool { self <= .mostPerMeal }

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

  /// A whole number as shown or typed in `unit`.
  public init?(figure: Int, in unit: EnergyUnit) {
    switch unit {
    case .calories: self.init(calories: figure)
    case .kilojoules: self.init(kilojoules: figure)
    }
  }

  /// Reads a figure as typed in `unit`. No meal reaches a million in either unit.
  public init?(typed text: String, in unit: EnergyUnit) {
    guard let figure = Int(typed: text, atMost: Self.mostPerMeal.figure(in: unit)) else {
      return nil
    }
    self.init(figure: figure, in: unit)
  }

  public var calories: Int {
    figure(in: .calories)
  }

  /// The whole number shown for this energy in `unit`, or for one of `count` equal shares of it,
  /// halves rounded up. It is rounded only once, and split so that no amount overflows.
  public func figure(in unit: EnergyUnit, sharedBy count: Int = 1) -> Int {
    let (scale, divisor) =
      switch unit {
      case .calories: (1000, Self.joulesPerCalorie * count)
      case .kilojoules: (1, count)
      }
    let (whole, rest) = kilojoules.quotientAndRemainder(dividingBy: divisor)
    return whole * scale + (rest * scale + divisor / 2) / divisor
  }

  /// What to store when this is typed over `old`. A figure is rounded when shown, so one left as
  /// it was keeps what is stored.
  func keeping(_ old: Energy, shownIn unit: EnergyUnit) -> Energy {
    figure(in: unit) == old.figure(in: unit) ? old : self
  }

  /// With a comma between thousands, whatever the phone's region.
  public func figureText(in unit: EnergyUnit) -> String {
    figure(in: unit).groupedText
  }

  /// For example "1,240 Cal".
  public func text(in unit: EnergyUnit) -> String {
    "\(figureText(in: unit)) \(unit.symbol)"
  }

  /// The same with the unit in words, for reading out.
  public func spoken(in unit: EnergyUnit) -> String {
    "\(figureText(in: unit)) \(unit.name.lowercased())"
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

extension Int {
  /// Within that share of `expected`, either side.
  func isWithin(percent: Int, of expected: Int) -> Bool {
    abs(self - expected) <= expected * percent / 100
  }

  /// With a comma between thousands, whatever the phone's region. Not for a negative number.
  public var groupedText: String {
    var text = String(self)
    for offset in stride(from: text.count - 3, to: 0, by: -3) {
      text.insert(",", at: text.index(text.startIndex, offsetBy: offset))
    }
    return text
  }

  /// A whole number as typed, from 0 to `most`, with a comma or space optionally before the last
  /// three digits; anything that could mean two things is refused. One such mark is enough, as
  /// nothing typed in the app reaches a million.
  init?(typed text: String, atMost most: Int) {
    let trimmed = text.unicodeScalars.drop(while: \.properties.isWhitespace)
      .reversed().drop(while: \.properties.isWhitespace).reversed()
    var figure = 0
    var digits = 0
    var isGrouped = false
    for scalar in trimmed {
      switch scalar {
      case "0"..."9":
        figure = figure * 10 + Int(scalar.value - 48)
        digits += 1
        // Stopping here also means a long run of digits cannot overflow.
        guard figure <= most else { return nil }
      case ",", " ", "\u{A0}", "\u{202F}":
        guard !isGrouped, digits > 0, trimmed.first != "0" else { return nil }
        isGrouped = true
        digits = 0
      default:
        return nil
      }
    }
    guard digits > 0, !isGrouped || digits == 3 else { return nil }
    self = figure
  }
}
