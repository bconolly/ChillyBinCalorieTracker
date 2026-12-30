/// The goal screen while it is being filled in: a goal weight, and a target that is suggested
/// until the person gives their own.
public struct GoalDraft: Hashable, Sendable {
  private struct Choice: Hashable {
    let target: Energy
    /// Nil when it was given before the direction was known.
    let direction: GoalDirection?
  }

  public private(set) var profile: Profile
  /// The goal being worked on, or nil when this is a first one.
  public let current: GoalPlan?
  public var pick: WeightPick
  private var choice: Choice?

  public init(profile: Profile, current: GoalPlan? = nil) {
    self.profile = profile
    self.current = current
    pick = current.map { WeightPick($0.goal) } ?? WeightPick()
  }

  /// Details saved while the draft is open. After a weigh-in what is picked and typed stays, and
  /// the suggestion follows the new weight. Any other change starts again, as the suggestion
  /// comes from all of them. True when it did.
  @discardableResult
  public mutating func update(profile new: Profile) -> Bool {
    var reweighed = profile
    reweighed.weight = new.weight
    if reweighed == new {
      profile = new
      return false
    }
    self = GoalDraft(profile: new, current: current)
    return true
  }

  private var checked: Result<GoalDirection, GoalPlan.Refusal>? {
    guard let goal = pick.weight else { return nil }
    return Result { () throws(GoalPlan.Refusal) in
      try GoalPlan.direction(from: profile, to: goal, over: current)
    }
  }

  /// Nil until a goal weight that passes is picked.
  public var direction: GoalDirection? {
    try? checked?.get()
  }

  /// For example "8 kg to lose".
  public var difference: String? {
    guard let direction, let goal = pick.weight else { return nil }
    return direction.toGo(from: profile.weight, to: goal)
  }

  /// The goal weight is one being worked on that the weight now has reached or passed.
  public var isGoalMet: Bool {
    guard let current, current.goal == pick.weight else { return false }
    return current.isMet(at: profile.weight)
  }

  /// Only for a goal weight that passes and is still ahead, so that nothing is suggested towards
  /// one that does not, or further past one.
  public var suggestion: TargetSuggestion? {
    if isGoalMet { return nil }
    return direction.flatMap { TargetCalculator.suggestion(for: profile, to: $0) }
  }

  /// The target shown, which is the one saved.
  public var target: Energy? {
    let now = direction
    // A target meant for losing is not carried over to gaining, or the other way.
    func holds(_ then: GoalDirection?) -> Bool { then == nil || now == nil || then == now }
    if let choice, holds(choice.direction) { return choice.target }
    if let current, holds(current.direction) { return current.target }
    return suggestion?.target
  }

  /// The formula gave less than the lowest target, and the person has not asked for more.
  public var isAtRaisedMinimum: Bool {
    guard let suggestion, suggestion.raisedToMinimum, let target else { return false }
    return target <= suggestion.target
  }

  public var canLower: Bool { target.map { $0 > Rules.lowestTarget } ?? false }
  public var canRaise: Bool { target.map { $0 < Rules.highestTarget } ?? false }

  /// One step up or down in the unit shown, held within the limits.
  public mutating func step(_ steps: Int, in unit: EnergyUnit) {
    guard let target else { return }
    let asked = target.figure(in: unit) + steps * Rules.targetStep(in: unit)
    let next = Energy(figure: max(asked, 0), in: unit)!
    choose(min(max(next, Rules.lowestTarget), Rules.highestTarget))
  }

  /// False when the text is not a figure in `unit`, which leaves the target as it was. A figure
  /// below the lowest target is taken and then refused, so that the screen can say why. One that
  /// shows as the lowest in Cal, the coarser unit, is taken as the lowest, or the refusal would
  /// read as refusing the lowest itself once the unit is switched.
  public mutating func type(_ text: String, in unit: EnergyUnit) -> Bool {
    guard let typed = Energy(typed: text, in: unit) else { return false }
    let lowest = Rules.lowestTarget
    choose(typed.calories == lowest.calories ? max(typed, lowest) : typed)
    return true
  }

  private mutating func choose(_ target: Energy) {
    choice = Choice(target: target, direction: direction)
  }

  private var checkedPlan: Result<GoalPlan, GoalPlan.Refusal>? {
    if case .failure(let refusal) = checked { return .failure(refusal) }
    guard let goal = pick.weight, let target else { return nil }
    return Result { () throws(GoalPlan.Refusal) in
      try GoalPlan.planned(profile: profile, goal: goal, target: target, over: current)
    }
  }

  /// What would be saved. Nil until it can be.
  public var plan: GoalPlan? {
    try? checkedPlan?.get()
  }

  /// Why it cannot be saved, once there is enough to say.
  public var refusal: GoalPlan.Refusal? {
    if case .failure(let refusal) = checkedPlan { return refusal }
    return nil
  }
}
