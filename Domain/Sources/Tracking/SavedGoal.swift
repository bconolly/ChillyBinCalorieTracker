/// A goal as a store keeps it, in plain values that are checked on the way back.
public struct GoalRecord: Hashable, Sendable {
  /// Saved by these names, so they stay as they are.
  private enum State: String {
    case active, reached, replaced
  }

  public var startKilograms, goalKilograms: Double
  public var targetKilojoules: Int
  public var quarters: Int
  public var state: String

  public init(
    startKilograms: Double, goalKilograms: Double, targetKilojoules: Int, quarters: Int,
    state: String
  ) {
    self.startKilograms = startKilograms
    self.goalKilograms = goalKilograms
    self.targetKilojoules = targetKilojoules
    self.quarters = quarters
    self.state = state
  }

  /// Nil for no goal, as there is then nothing to keep.
  /// Whether `state` is one of the names a goal is saved by.
  public static func knows(_ state: String) -> Bool {
    State(rawValue: state) != nil
  }

  /// Whether a goal saved as `state` is still being worked on.
  public static func isOpen(_ state: String) -> Bool {
    State(rawValue: state) == .active
  }

  public init?(_ goal: Goal) {
    let plan: GoalPlan
    let state: State
    var passed = 0
    switch goal {
    case .notSet: return nil
    case .active(let active, let quarters): (plan, state, passed) = (active, .active, quarters)
    case .reached(let ended): (plan, state) = (ended, .reached)
    case .replaced(let ended): (plan, state) = (ended, .replaced)
    }
    self.init(
      startKilograms: plan.start.kilograms, goalKilograms: plan.goal.kilograms,
      targetKilojoules: plan.target.kilojoules, quarters: passed, state: state.rawValue)
  }

  public func checked() throws(StoreError) -> Goal {
    guard let state = State(rawValue: state), (0...3).contains(quarters),
      let start = Weight(kilograms: startKilograms), let goal = Weight(kilograms: goalKilograms),
      let target = Energy(kilojoules: targetKilojoules),
      let plan = try? GoalPlan(start: start, goal: goal, target: target)
    else { throw .unreadableData }
    switch state {
    case .active: return .active(plan, quarters: quarters)
    case .reached: return .reached(plan)
    case .replaced: return .replaced(plan)
    }
  }
}
