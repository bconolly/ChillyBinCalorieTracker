extension Weight {
  /// Weights are picked and shown to 0.1 kg, so they are compared in whole tenths. Two that show
  /// the same are then the same, and quarters fall exactly where the shown figures say.
  var tenths: Int { Int((kilograms * 10).rounded()) }

  /// The nearest weight that can be picked, which is what is checked and so what is kept.
  var toTenth: Weight {
    // Every range ends on a whole tenth, so rounding cannot leave it.
    Weight(kilograms: Double(tenths) / 10)!
  }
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

  /// Whether `now` is at the goal weight or past it.
  public func isMet(at now: Weight) -> Bool {
    direction == .lose ? now.tenths <= goal.tenths : now.tenths >= goal.tenths
  }

  /// The direction and the refusals of a goal weight, which are known before there is a target.
  /// A goal weight that is kept from `current` also keeps its direction, so that its target can
  /// still be changed once the weight now has reached it.
  public static func direction(
    from profile: Profile, to goal: Weight, over current: GoalPlan? = nil
  ) throws(Refusal) -> GoalDirection {
    let kept = current.flatMap { $0.goal.tenths == goal.tenths ? $0 : nil }
    guard kept != nil || goal.tenths != profile.weight.tenths else { throw .sameAsWeightNow }
    guard !isBelowBMIRange(goal, at: profile.height) else { throw .belowBMIRange }
    return kept?.direction ?? (goal.tenths < profile.weight.tenths ? .lose : .gain)
  }

  /// For details corrected after the goal was saved.
  public func isBelowBMIRange(at height: Height) -> Bool {
    Self.isBelowBMIRange(goal, at: height)
  }

  private static func isBelowBMIRange(_ goal: Weight, at height: Height) -> Bool {
    // Worked in tenths of a kg and whole centimetres, so that a weight exactly on the line is
    // not put below it by rounding.
    let centimetres = height.centimetres
    return Double(goal.tenths) * 1000 < Rules.lowestBMIForAGoal * centimetres * centimetres
  }

  public init(profile: Profile, goal: Weight, target: Energy) throws(Refusal) {
    _ = try Self.direction(from: profile, to: goal)
    try self.init(start: profile.weight, goal: goal, target: target)
  }

  /// What a saved goal must still pass. The healthy range is not asked again, as the height may
  /// have been corrected since. The target may be a suggestion, a changed one or one typed with
  /// no suggestion at all, so it is checked here however it was reached.
  init(start: Weight, goal: Weight, target: Energy) throws(Refusal) {
    guard goal.tenths != start.tenths else { throw .sameAsWeightNow }
    guard Rules.targets.contains(target) else {
      throw target < Rules.lowestTarget ? .targetTooLow : .targetTooHigh
    }
    self.start = start.toTenth
    self.goal = goal.toTenth
    self.target = target
  }

  /// The plan to save for a goal weight and target. With the goal weight of `current`, only the
  /// target changes, so the start stays.
  public static func planned(
    profile: Profile, goal: Weight, target: Energy, over current: GoalPlan?
  ) throws(Refusal) -> GoalPlan {
    guard let current, current.goal.tenths == goal.tenths else {
      return try GoalPlan(profile: profile, goal: goal, target: target)
    }
    _ = try direction(from: profile, to: goal, over: current)
    return try GoalPlan(start: current.start, goal: current.goal, target: target)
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

    /// The goal being worked on once this is saved. One that has ended is not.
    public var open: Goal {
      let after = next ?? goal
      guard case .active = after else { return .notSet }
      return after
    }

    init(_ goal: Goal, next: Goal? = nil) {
      self.goal = goal
      self.next = next
    }
  }

  /// What is being worked on, or nil when nothing is.
  public var activePlan: GoalPlan? {
    guard case .active(let plan, _) = self else { return nil }
    return plan
  }

  /// How many quarters of the way have counted, the fourth being the goal reached.
  var quartersPassed: Int {
    switch self {
    case .active(_, let quarters): quarters
    case .reached: 4
    case .notSet, .replaced: 0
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

extension GoalDirection {
  /// For example "8 kg to lose".
  public func toGo(from now: Weight, to goal: Weight) -> String {
    let tenths = self == .lose ? now.tenths - goal.tenths : goal.tenths - now.tenths
    if tenths == 0 { return "At your goal weight" }
    if tenths < 0 {
      return "\(Weight.text(tenths: -tenths)) \(self == .lose ? "below" : "above") your goal weight"
    }
    return "\(Weight.text(tenths: tenths)) to \(self == .lose ? "lose" : "gain")"
  }
}
