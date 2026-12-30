import TestSupport
import Testing

@testable import Tracking

struct GoalPlanTests {
  @Test func worksOutTheDirectionFromTheTwoWeights() throws {
    let lose = try plan(from: 80, to: 72)
    #expect(lose.direction == .lose)
    #expect(lose.start.kilograms == 80)
    #expect(lose.target == Rules.lowestTarget)
    #expect(try plan(from: 60, to: 65).direction == .gain)
    #expect(try plan(from: 80, to: 79.9).direction == .lose)
  }

  /// Weights are shown to 0.1 kg, so two that show the same are the same.
  @Test(arguments: [70.0, 70.04, 69.96])
  func refusesAGoalThatShowsAsTheWeightNow(goal: Double) {
    #expect(throws: GoalPlan.Refusal.sameAsWeightNow) { try plan(from: 70, to: goal) }
  }

  @Test func refusesATargetOutsideTheLimits() throws {
    #expect(throws: GoalPlan.Refusal.targetTooLow) { try plan(calories: 1199) }
    #expect(try plan(calories: 1200).target.calories == 1200)
    #expect(Rules.highestTarget == Energy.mostPerMeal)
    #expect(try plan(calories: 20_000).target == Rules.highestTarget)
    #expect(throws: GoalPlan.Refusal.targetTooHigh) { try plan(calories: 20_001) }
  }

  @Test func holdsATypedTargetWithoutAGenderToTheSameFloor() throws {
    #expect(throws: GoalPlan.Refusal.targetTooLow) {
      try plan(calories: 1199, gender: .preferNotToSay)
    }
    #expect(try plan(calories: 1500, gender: .preferNotToSay).target.calories == 1500)
  }

  /// At 200 cm a BMI of 18.5 is exactly 74 kg.
  @Test func refusesAGoalBelowTheLowestBMIForTheHeight() throws {
    #expect(try plan(from: 90, to: 74, height: 200).goal.kilograms == 74)
    #expect(throws: GoalPlan.Refusal.belowBMIRange) { try plan(from: 90, to: 73.9, height: 200) }
  }

  /// Gaining towards a weight that is still below the line is refused too.
  @Test func refusesSomeoneAlreadyBelowItWhoWouldStayBelow() throws {
    #expect(throws: GoalPlan.Refusal.belowBMIRange) { try plan(from: 60, to: 70, height: 200) }
    #expect(throws: GoalPlan.Refusal.belowBMIRange) { try plan(from: 60, to: 55, height: 200) }
    #expect(try plan(from: 60, to: 74, height: 200).direction == .gain)
  }

  @Test func alwaysRefusesEqualWeightsMinorsAndLowTargets() {
    #expect(
      checkProperty { random in
        let now = Int.random(in: 250...3500, using: &random)
        let low = Int.random(in: 0..<1200, using: &random)
        let minor = Int.random(in: Int.min..<18, using: &random)
        let profile = randomProfile(&random, tenths: now)
        let goal = Weight(kilograms: Double(Int.random(in: 250...3500, using: &random)) / 10)!
        return Age(years: minor) == nil
          && refusal(profile, profile.weight, Rules.lowestTarget) == .sameAsWeightNow
          && refusal(profile, goal, Energy(calories: low)!) != nil
      })
  }

  @Test func neverAcceptsAGoalBelowTheLowestBMI() {
    #expect(
      checkProperty { random in
        let profile = randomProfile(&random, tenths: .random(in: 250...3500, using: &random))
        let goal = Weight(kilograms: Double(Int.random(in: 250...3500, using: &random)) / 10)!
        let metres = profile.height.centimetres / 100
        let isBelow = goal.kilograms / (metres * metres) < 18.5
        let got = refusal(profile, goal, Rules.lowestTarget)
        if goal.tenths == profile.weight.tenths { return got == .sameAsWeightNow }
        return got == (isBelow ? .belowBMIRange : nil)
      })
  }

  @Test func everySuggestionCanBeSaved() {
    #expect(
      checkProperty { random in
        var profile = randomProfile(&random, tenths: .random(in: 250...3500, using: &random))
        profile.gender = Bool.random(using: &random) ? .male : .female
        return [GoalDirection.lose, .gain].allSatisfy { direction in
          let target = TargetCalculator.suggestion(for: profile, to: direction)!.target
          return target >= Rules.lowestTarget && target <= Rules.highestTarget
        }
      })
  }
}

struct GoalTests {
  @Test func savingStartsAGoalWithNoQuarters() throws {
    let eighty = try plan(from: 80, to: 70)
    let change = try #require(Goal.notSet.after(.save(eighty)))
    #expect(change == Goal.Change(.active(eighty, quarters: 0)))
  }

  @Test func countsQuartersOfTheWayAndReachesTheGoal() throws {
    let losing = try plan(from: 80, to: 70)
    let gaining = try plan(from: 70, to: 80)
    for (plan, weights) in [
      (losing, [77.6, 77.5, 75, 72.5, 70.1]), (gaining, [72.4, 72.5, 75, 77.5, 79.9]),
    ] {
      var goal = Goal.active(plan, quarters: 0)
      var reached: [Int] = []
      for kilograms in weights {
        if let change = goal.after(.weighIn(try weight(kilograms))) { goal = change.goal }
        guard case .active(_, let quarters) = goal else { break }
        reached.append(quarters)
      }
      #expect(reached == [0, 1, 2, 3, 3])
      #expect(goal.after(.weighIn(plan.goal)) == Goal.Change(.reached(plan)))
    }
  }

  @Test func changesNothingWhenNoHigherQuarterIsPassed() throws {
    let goal = try Goal.active(plan(from: 80, to: 70), quarters: 2)
    for kilograms in [90, 80, 77, 75, 72.6] {
      #expect(goal.after(.weighIn(try weight(kilograms))) == nil)
    }
  }

  @Test func aDifferentGoalWeightReplacesTheGoalFromTheWeightNow() throws {
    let old = try plan(from: 80, to: 70)
    let new = try plan(from: 75, to: 68)
    let change = Goal.active(old, quarters: 2).after(.save(new))
    #expect(change == Goal.Change(.replaced(old), next: .active(new, quarters: 0)))
  }

  /// Saved later, at a new weight, so that the start would move if it were taken from the save.
  @Test func aNewTargetKeepsTheProgress() throws {
    let old = try plan(from: 80, to: 70)
    let goal = Goal.active(old, quarters: 2)
    for calories in [1500, 20_000] {
      let change = try #require(goal.after(.save(plan(from: 75, to: 70.04, calories: calories))))
      guard case .active(let saved, let quarters) = change.goal else {
        Issue.record("not active")
        return
      }
      #expect(quarters == 2)
      #expect(saved.start == old.start)
      #expect(saved.goal == old.goal)
      #expect(saved.target.calories == calories)
      #expect(change.next == nil)
    }
  }

  @Test func savingWithNothingChangedChangesNothing() throws {
    let goal = try Goal.active(plan(from: 80, to: 70), quarters: 2)
    #expect(goal.after(.save(try plan(from: 75, to: 70))) == nil)
  }

  @Test func refusesEveryOtherMove() throws {
    let plan = try plan(from: 80, to: 70)
    #expect(Goal.notSet.after(.weighIn(plan.goal)) == nil)
    for ended in [Goal.reached(plan), .replaced(plan)] {
      #expect(ended.after(.weighIn(plan.goal)) == nil)
      #expect(ended.after(.save(try GoalPlanTests.other())) == nil)
    }
  }

  /// Walks at random from no goal, holding every move against the table of states.
  @Test func makesOnlyTheListedMoves() {
    #expect(
      checkProperty { random in
        var goal = Goal.notSet
        for _ in 0..<40 {
          let event = randomEvent(&random)
          let change = goal.after(event)
          guard isListed(change, from: goal, on: event) else { return false }
          if let change { goal = change.next ?? change.goal }
          // A reached goal stays ended, so now and then start again to keep walking.
          if case .reached = goal, Int.random(in: 0..<4, using: &random) == 0 {
            goal = .notSet
          }
        }
        return true
      })
  }
}

extension GoalPlanTests {
  fileprivate static func other() throws -> GoalPlan {
    try plan(from: 90, to: 85)
  }
}

private func weight(_ kilograms: Double) throws -> Weight {
  try #require(Weight(kilograms: kilograms))
}

private func plan(
  from now: Double = 80, to goal: Double = 70, height: Double = 170,
  calories: Int = 1200, gender: Gender = .female
) throws -> GoalPlan {
  let profile = try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: height)),
    gender: gender, weight: weight(now), activity: .mostlySitting)
  return try GoalPlan(
    profile: profile, goal: weight(goal), target: #require(Energy(calories: calories)))
}

private func randomProfile(_ random: inout SeededGenerator, tenths: Int) -> Profile {
  Profile(
    age: Age(years: .random(in: Rules.ages, using: &random))!,
    height: Height(centimetres: Double(Int.random(in: 90...250, using: &random)))!,
    gender: Gender.allCases.randomElement(using: &random)!,
    weight: Weight(kilograms: Double(tenths) / 10)!,
    activity: ActivityLevel.allCases.randomElement(using: &random)!)
}

private func refusal(_ profile: Profile, _ goal: Weight, _ target: Energy) -> GoalPlan.Refusal? {
  do {
    _ = try GoalPlan(profile: profile, goal: goal, target: target)
    return nil
  } catch {
    return error
  }
}

/// Weights are kept close together, so that walks reach quarters, goals and repeats.
private func randomEvent(_ random: inout SeededGenerator) -> Goal.Event {
  let now = Int.random(in: 700...780, using: &random)
  if Bool.random(using: &random) {
    return .weighIn(Weight(kilograms: Double(now) / 10)!)
  }
  var goal = [700, 740, 780].randomElement(using: &random)!
  if goal == now { goal += 1 }
  let profile = Profile(
    age: Age(years: 30)!, height: Height(centimetres: 170)!, gender: .female,
    weight: Weight(kilograms: Double(now) / 10)!, activity: .mostlySitting)
  let target = [Rules.lowestTarget, Rules.highestTarget].randomElement(using: &random)!
  return .save(
    try! GoalPlan(profile: profile, goal: Weight(kilograms: Double(goal) / 10)!, target: target))
}

private func isListed(_ change: Goal.Change?, from goal: Goal, on event: Goal.Event) -> Bool {
  switch (goal, event) {
  case (.notSet, .save(let plan)):
    return change == Goal.Change(.active(plan, quarters: 0))
  case (.active(let old, let quarters), .save(let new)):
    if old.goal.tenths == new.goal.tenths {
      if old.target == new.target { return change == nil }
      guard case .active(let saved, let kept) = change?.goal, change?.next == nil else {
        return false
      }
      return kept == quarters && saved.start == old.start && saved.goal == old.goal
        && saved.target == new.target
    }
    return change == Goal.Change(.replaced(old), next: .active(new, quarters: 0))
  case (.active(let plan, let quarters), .weighIn(let now)):
    let whole = plan.start.tenths - plan.goal.tenths
    let done = plan.start.tenths - now.tenths
    // Signs differ between losing and gaining, and the division takes them out.
    let share = Double(done) / Double(whole)
    if share >= 1 { return change == Goal.Change(.reached(plan)) }
    let passed = (1...3).filter { share >= Double($0) / 4 }.max() ?? 0
    if passed <= quarters { return change == nil }
    return change == Goal.Change(.active(plan, quarters: passed))
  case (.notSet, .weighIn), (.reached, _), (.replaced, _):
    return change == nil
  }
}
