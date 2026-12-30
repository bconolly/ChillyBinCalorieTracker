extension Growth {
  /// The garden's items as each is said of, in the order it gains them, one to each place in the
  /// picture and in the order of their drawings.
  static let gardenItemNames = [
    "an orange flower", "a purple flower", "a red flower", "a mushroom", "a bird", "a ladybird",
    "a snail", "a pond", "a bee", "a frog", "a strawberry", "the sun",
  ]

  /// What Sprig has that it did not at `earlier`, in the order it was gained. Items without a
  /// place in the picture have no name, so they are counted.
  public func gains(since earlier: Growth) -> [String] {
    let stages = Stage.allCases.filter { $0 > earlier.stage && $0 <= stage }
    let held = earlier.gardenItems
    let has = max(gardenItems, held)
    let places = Self.gardenItemNames.count
    var gained =
      stages.flatMap(\.brings) + Self.gardenItemNames[min(held, places)..<min(has, places)]
    let others = has - max(held, places)
    if others > 0 {
      gained.append("\(others) more \(others == 1 ? "thing" : "things") for the garden")
    }
    return gained
  }
}

extension Growth.Stage {
  /// What the drawing of this stage first shows.
  fileprivate var brings: [String] {
    switch self {
    case .seed: []
    case .sprout: ["arms", "feet"]
    case .leafy: ["a watering can"]
    case .flower: ["a flower"]
    case .garden: ["a tree", "a butterfly"]
    }
  }
}

/// What is shown for a weigh-in that passed a milestone. It names no weight.
public struct Celebration: Hashable, Sendable, Identifiable {
  public let milestone: Milestone
  /// Nil when growth cannot be told.
  private let growth: GrowthChange?

  /// Nil when there is nothing to celebrate.
  public init?(milestone: Milestone?, growth: GrowthChange?) {
    guard let milestone else { return nil }
    self.milestone = milestone
    self.growth = growth
  }

  public init?(_ result: WeighInResult) {
    self.init(milestone: result.milestone, growth: result.growth)
  }

  public var id: Self { self }

  public var headline: String {
    switch milestone {
    case .quarter(1): "A quarter of the way!"
    case .quarter(2): "Halfway!"
    case .quarter: "Three quarters!"
    case .goalReached: "You reached your goal!"
    }
  }

  public var message: String {
    switch milestone {
    case .quarter(1): "You’re a quarter of the way to your goal weight."
    case .quarter(2): "You’re halfway to your goal weight."
    case .quarter: "You’re three quarters of the way to your goal weight."
    case .goalReached: "Ready for another? Set a new goal."
    }
  }

  public var asksForNewGoal: Bool { milestone == .goalReached }

  /// What to draw Sprig as.
  public var sprig: Growth { growth?.after ?? .standing }

  /// Nil unless Sprig is known to have grown.
  public var grownWords: String? {
    grown == nil ? nil : "Sprig has grown"
  }

  /// What is new, or that Sprig is bigger when there is nothing to name. Nil with `grownWords`.
  public var newWords: String? {
    guard let grown else { return nil }
    let gains = grown.after.gains(since: grown.before)
    guard let last = gains.last else { return "Sprig is a little bigger." }
    let others = gains.dropLast().joined(separator: ", ")
    return "New: \(others.isEmpty ? last : "\(others) and \(last)")."
  }

  private var grown: GrowthChange? {
    growth.flatMap { $0.after.points > $0.before.points ? $0 : nil }
  }
}
