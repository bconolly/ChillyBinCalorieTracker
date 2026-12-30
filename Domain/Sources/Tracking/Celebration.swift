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
    case .leafy: ["a chilly bin"]
    case .flower: ["a flower", "a red bag"]
    case .garden: ["a tree", "a butterfly"]
    }
  }
}

extension Milestone {
  /// Its place in the order they are passed in.
  fileprivate var rank: Int {
    switch self {
    case .quarter(let quarter): quarter
    case .goalReached: 4
    }
  }
}

/// What is shown for a weigh-in that passed a milestone. It names no weight.
public struct Celebration: Hashable, Sendable, Identifiable {
  public private(set) var milestone: Milestone
  /// Nil when growth cannot be told.
  private var growth: GrowthChange?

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

  /// The one celebration for two that waited together: the higher milestone, with all that was
  /// gained across both. They may come in either order.
  public func followed(by later: Celebration) -> Celebration {
    var both = self
    if later.milestone.rank > milestone.rank { both.milestone = later.milestone }
    let known = [growth, later.growth].compactMap(\.self)
    if let first = known.min(by: { $0.before.points < $1.before.points }),
      let last = known.max(by: { $0.after.points < $1.after.points })
    {
      both.growth = GrowthChange(before: first.before, after: last.after)
    }
    return both
  }

  private var grown: GrowthChange? {
    growth.flatMap { $0.after.points > $0.before.points ? $0 : nil }
  }
}
