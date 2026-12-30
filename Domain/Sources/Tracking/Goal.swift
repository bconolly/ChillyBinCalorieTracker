extension Weight {
  /// Weights are picked and shown to 0.1 kg, so they are compared in whole tenths. Two that show
  /// the same are then the same, and quarters fall exactly where the shown figures say.
  var tenths: Int { Int((kilograms * 10).rounded()) }
}

/// What a person has set out to do. A plan that exists has passed the checks.
public struct GoalPlan: Hashable, Sendable {
  public enum Refusal: Error, Equatable {
    case sameAsWeightNow
    /// The goal weight is below the BMI the app will set a goal for. BMI is a poor guide for some
    /// people, such as athletes, pregnant and older people and some ethnic groups, so this says
    /// nothing about health: the person is to ask a doctor.
    case belowBMIRange
    case targetTooLow, targetTooHigh
  }

  /// The weight when the goal was saved.
  public let start: Weight
  public let goal: Weight
  public fileprivate(set) var target: Energy

  public var direction: GoalDirection {
    goal.tenths < start.tenths ? .lose : .gain
  }

  /// The target may be a suggestion, a changed one or one typed with no suggestion at all, so it
  /// is checked here however it was reached.
  public init(profile: Profile, goal: Weight, target: Energy) throws(Refusal) {
    guard goal.tenths != profile.weight.tenths else { throw .sameAsWeightNow }
    // Worked in tenths of a kg and whole centimetres, so that a weight exactly on the line is
    // not put below it by rounding.
    let centimetres = profile.height.centimetres
    guard Double(goal.tenths) * 1000 >= Rules.lowestBMIForAGoal * centimetres * centimetres else {
      throw .belowBMIRange
    }
    guard target >= Rules.lowestTarget else { throw .targetTooLow }
    guard target <= Rules.highestTarget else { throw .targetTooHigh }
    self.start = profile.weight
    self.goal = goal
    self.target = target
  }

  /// How many quarters of the way from the start to the goal weight `now` is. 4 or more is the
  /// goal reached, and a weight the other side of the start gives nothing above 0.
  fileprivate func quarters(at now: Weight) -> Int {
    // Both are negative when gaining, so the signs cancel.
    4 * (start.tenths - now.tenths) / (start.tenths - goal.tenths)
  }
}

/// One goal, from before it is saved until it ends.
public enum Goal: Hashable, Sendable {
  case notSet
  /// `quarters` is the highest passed so far, from 0 to 3.
  case active(GoalPlan, quarters: Int)
  case reached(GoalPlan)
  /// Closed early by a goal with a different goal weight.
  case replaced(GoalPlan)

  public enum Event: Sendable {
    case save(GoalPlan)
    case weighIn(Weight)
  }

  /// What a move leaves behind, to be saved together.
  public struct Change: Hashable, Sendable {
    /// This goal after the move.
    public let goal: Goal
    /// The goal that takes over from a replaced one.
    public let next: Goal?

    init(_ goal: Goal, next: Goal? = nil) {
      self.goal = goal
      self.next = next
    }
  }

  /// The one way a goal changes. Nil when nothing changes: a move that is not listed, or a save
  /// with nothing new in it.
  public func after(_ event: Event) -> Change? {
    switch (self, event) {
    case (.notSet, .save(let plan)):
      return Change(.active(plan, quarters: 0))
    case (.active(let old, let passed), .save(let new)):
      if old.goal.tenths != new.goal.tenths {
        return Change(.replaced(old), next: .active(new, quarters: 0))
      }
      guard old.target != new.target else { return nil }
      // Only the target is taken, so that the start and the progress stay.
      var kept = old
      kept.target = new.target
      return Change(.active(kept, quarters: passed))
    case (.active(let plan, let passed), .weighIn(let now)):
      let quarters = plan.quarters(at: now)
      if quarters >= 4 { return Change(.reached(plan)) }
      return quarters > passed ? Change(.active(plan, quarters: quarters)) : nil
    default:
      return nil
    }
  }
}
