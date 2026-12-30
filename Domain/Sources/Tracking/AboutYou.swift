/// "About you" while it is being picked. Nothing is chosen for the person.
public struct AboutYou: Hashable, Sendable {
  public static let ages = Rules.ages
  /// Whole centimetres.
  public static let heights = whole(Rules.heights)
  /// Whole kilograms. Tenths are picked beside them.
  public static let weights = whole(Rules.weights)

  public var age: Int?
  public var centimetres: Int?
  public var gender: Gender?
  public var weightPick = WeightPick()
  public var activity: ActivityLevel?

  public init() {}

  /// Details saved earlier, to be changed.
  public init(_ profile: Profile) {
    age = profile.age.years
    centimetres = Int(profile.height.centimetres.rounded())
    gender = profile.gender
    weightPick = WeightPick(profile.weight)
    activity = profile.activity
  }

  /// Nil until everything is chosen.
  public var profile: Profile? {
    guard let age = age.flatMap(Age.init(years:)), let gender, let weight = weightPick.weight,
      let activity,
      let height = centimetres.flatMap({ Height(centimetres: Double($0)) })
    else { return nil }
    return Profile(age: age, height: height, gender: gender, weight: weight, activity: activity)
  }

  private static func whole(_ range: ClosedRange<Double>) -> ClosedRange<Int> {
    Int(range.lowerBound)...Int(range.upperBound)
  }
}

/// A weight while it is being picked, as whole kilograms with a tenth beside them.
public struct WeightPick: Hashable, Sendable {
  public var kilograms: Int? {
    didSet { if !tenths.contains(tenth) { tenth = 0 } }
  }
  public var tenth = 0

  public init() {}

  public init(_ weight: Weight) {
    let parts = weight.tenths.quotientAndRemainder(dividingBy: 10)
    (kilograms, tenth) = (parts.quotient, parts.remainder)
  }

  /// The tenths that can be added to the whole kilograms, none above the heaviest weight.
  public var tenths: ClosedRange<Int> {
    kilograms == AboutYou.weights.upperBound ? 0...0 : 0...9
  }

  public var weight: Weight? {
    kilograms.flatMap { Weight(kilograms: Double($0 * 10 + tenth) / 10) }
  }
}

/// Whether a wheel has a row for no figure. It is made when the wheel opens and kept while it is
/// open, so that no row goes from under a wheel being turned.
public struct EmptyWheelRow: Sendable {
  private let openedEmpty: Bool

  public init(openedOn figure: Int?) {
    openedEmpty = figure == nil
  }

  /// A held figure can be taken away under an open wheel, when the details it came from change.
  public func isOffered(for figure: Int?) -> Bool {
    openedEmpty || figure == nil
  }
}

extension Height {
  /// To the whole centimetre, as it is picked.
  public var text: String { "\(Int(centimetres.rounded())) cm" }
}

extension Weight {
  /// To 0.1 kg, with no tenth shown when it is none.
  public var text: String { Self.text(tenths: tenths) }

  static func text(tenths: Int) -> String {
    "\(tenths.tenthsText) kg"
  }
}

extension Int {
  /// A weight in tenths of a gram, for example "106.4 g".
  var tenthGramsText: String { "\(tenthsText) g" }

  /// A count of tenths as a figure, with no tenth shown when it is none: 1064 is "106.4".
  var tenthsText: String {
    let (whole, tenth) = quotientAndRemainder(dividingBy: 10)
    return tenth == 0 ? "\(whole)" : "\(whole).\(tenth)"
  }
}
