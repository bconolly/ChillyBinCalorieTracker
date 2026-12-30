/// How far Sprig has grown. Only the points are kept, and everything Sprig has follows from them,
/// so nothing can be taken away while they only go up.
public struct Growth: Hashable, Sendable {
  /// In the order they are grown through.
  public enum Stage: Int, CaseIterable, Comparable, Sendable {
    case seed, sprout, leafy, flower, garden

    public static func < (left: Stage, right: Stage) -> Bool {
      left.rawValue < right.rawValue
    }

    /// Nil in the garden, which only keeps gaining items.
    fileprivate var next: Stage? { Stage(rawValue: rawValue + 1) }
  }

  /// What growth is earned for. Whether one has been earned before is for the caller to know.
  public enum Event: Sendable {
    case firstMealOfDay, dayNearTarget, milestone
  }

  public enum PlayAction: CaseIterable, Sendable {
    case wave, water, smellFlower, chaseButterfly

    /// The stage that brings what the action uses.
    var earliestStage: Stage {
      switch self {
      case .wave: .seed
      case .water: .sprout
      case .smellFlower: .flower
      case .chaseButterfly: .garden
      }
    }
  }

  public private(set) var points: Int

  public init() {
    points = 0
  }

  /// For points read back from a store. Nil for a count that cannot be right.
  public init?(points: Int) {
    guard (0...Rules.mostGrowthPoints).contains(points) else { return nil }
    self.points = points
  }

  public var stage: Stage {
    // A seed needs no points, so there is always one reached.
    Stage.allCases.last { Rules.points(toReach: $0) <= points }!
  }

  /// How many things the garden has gained since Sprig reached it.
  public var gardenItems: Int {
    stage == .garden ? pointsInGarden / Rules.pointsPerGardenItem : 0
  }

  /// From 0 up to, but not, 1: how far Sprig is towards the next stage, or in the garden towards
  /// the next item. A drawing uses it to make Sprig slightly bigger with each point.
  public var progress: Double {
    guard let next = stage.next else {
      let into = pointsInGarden % Rules.pointsPerGardenItem
      return Double(into) / Double(Rules.pointsPerGardenItem)
    }
    return Double(points - Rules.points(toReach: stage)) / Double(cost(upTo: next))
  }

  /// What Sprig can be played with, each kept once earned.
  public var playActions: [PlayAction] {
    PlayAction.allCases.filter { $0.earliestStage <= stage }
  }

  /// The one way Sprig grows.
  public func after(_ event: Event) -> Growth {
    var grown = self
    // Stops at the limit, so that what is saved can always be read back.
    grown.points = min(points + worth(of: event), Rules.mostGrowthPoints)
    return grown
  }

  private var pointsInGarden: Int {
    points - Rules.points(toReach: .garden)
  }

  /// The whole of this stage, from its own total to that of `next`.
  private func cost(upTo next: Stage) -> Int {
    Rules.points(toReach: next) - Rules.points(toReach: stage)
  }

  private func worth(of event: Event) -> Int {
    switch event {
    case .firstMealOfDay: Rules.pointsForFirstMealOfDay
    case .dayNearTarget: Rules.pointsForDayNearTarget
    // Before the garden it is worth the whole stage, so that Sprig always moves up at least one.
    case .milestone:
      stage.next.map(cost(upTo:)) ?? Rules.gardenItemsPerMilestone * Rules.pointsPerGardenItem
    }
  }
}
