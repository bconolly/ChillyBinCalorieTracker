import TestSupport
import Testing
import Tracking

private func person(_ gender: Gender = .female, now: Double = 82, age: Int = 40) throws -> Profile {
  try Profile(
    age: #require(Age(years: age)), height: #require(Height(centimetres: 170)), gender: gender,
    weight: #require(Weight(kilograms: now)), activity: .mostlyOnFoot)
}

private func picking(_ kilograms: Int, _ draft: GoalDraft) -> GoalDraft {
  var draft = draft
  draft.pick.kilograms = kilograms
  return draft
}

private func expectType(
  _ text: String, into draft: inout GoalDraft, taken: Bool, in unit: EnergyUnit = .calories,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  let got = draft.type(text, in: unit)
  #expect(got == taken, sourceLocation: sourceLocation)
}

private func calories(_ draft: GoalDraft) -> Int? { draft.target?.calories }

struct GoalDraftTests {
  @Test func nothingIsChosenOrSuggestedUntilAWeightIsPicked() throws {
    let draft = GoalDraft(profile: try person())
    #expect(draft.pick.kilograms == nil)
    #expect(draft.difference == nil)
    #expect(draft.suggestion == nil)
    #expect(draft.target == nil)
    #expect(draft.plan == nil)
    #expect(draft.refusal == nil)
  }

  @Test func showsTheDifferenceAndSuggestsATargetThatCanBeSaved() throws {
    let profile = try person()
    let draft = picking(74, GoalDraft(profile: profile))
    #expect(draft.difference == "8 kg to lose")
    #expect(draft.suggestion == TargetCalculator.suggestion(for: profile, to: .lose))
    #expect(draft.target == draft.suggestion?.target)
    #expect(draft.plan?.goal.kilograms == 74)
    #expect(picking(90, draft).difference == "8 kg to gain")
  }

  @Test func suggestsNothingForAGoalThatIsRefused() throws {
    for (kilograms, refusal) in [(82, GoalPlan.Refusal.sameAsWeightNow), (50, .belowBMIRange)] {
      let draft = picking(kilograms, GoalDraft(profile: try person()))
      #expect(draft.refusal == refusal)
      #expect(draft.suggestion == nil)
      #expect(draft.target == nil)
      #expect(draft.plan == nil)
    }
  }

  @Test func withNoGenderThePersonGivesTheTarget() throws {
    var draft = picking(74, GoalDraft(profile: try person(.preferNotToSay)))
    #expect(draft.suggestion == nil)
    #expect(draft.target == nil)
    #expect(draft.plan == nil)
    expectType("1,800", into: &draft, taken: true)
    #expect(draft.plan?.target.calories == 1800)
  }

  @Test(arguments: EnergyUnit.allCases)
  func aTypedTargetIsCheckedAndOneTooLowCannotBeSaved(unit: EnergyUnit) throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    let suggested = draft.target
    let lowest = Rules.lowestTarget.figure(in: unit)
    expectType("lots", into: &draft, taken: false, in: unit)
    expectType(
      String(Energy.mostPerMeal.figure(in: unit) + 1), into: &draft, taken: false, in: unit)
    #expect(draft.target == suggested)
    // Far enough under that it does not show as the lowest target in the other unit.
    expectType(String(lowest - 5), into: &draft, taken: true, in: unit)
    #expect(draft.refusal == .targetTooLow)
    #expect(draft.plan == nil)
  }

  /// 5,020 kJ and 5,021 kJ are both shown as 1,200 Cal, so refusing one would read as refusing
  /// the lowest target itself once the unit is switched.
  @Test(arguments: [("5019", true), ("5020", true), ("5021", true), ("5018", false)])
  func aFigureShownAsTheLowestTargetIsTakenAsIt(figure: String, taken: Bool) throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    expectType(figure, into: &draft, taken: true, in: .kilojoules)
    #expect((draft.target == Rules.lowestTarget) == taken)
    #expect(draft.refusal == (taken ? nil : .targetTooLow))
  }

  @Test(arguments: EnergyUnit.allCases)
  func stepsStayWithinTheLimits(unit: EnergyUnit) throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    let start = try #require(draft.target?.figure(in: unit))
    let step = Rules.targetStep(in: unit)
    draft.step(1, in: unit)
    #expect(draft.target?.figure(in: unit) == start + step)
    let lowest = Rules.lowestTarget.figure(in: unit)
    expectType(String(lowest + 20), into: &draft, taken: true, in: unit)
    draft.step(-1, in: unit)
    #expect(draft.target == Rules.lowestTarget)
    #expect(!draft.canLower)
    expectType(String(Rules.highestTarget.figure(in: unit)), into: &draft, taken: true, in: unit)
    draft.step(1, in: unit)
    #expect(draft.target == Rules.highestTarget)
    #expect(!draft.canRaise)
  }

  /// A target chosen for losing is not carried over to gaining.
  @Test func aChosenTargetStaysUntilTheDirectionChanges() throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    expectType("1700", into: &draft, taken: true)
    #expect(calories(picking(70, draft)) == 1700)
    let gaining = picking(90, draft)
    #expect(gaining.target == gaining.suggestion?.target)
    #expect(calories(picking(74, picking(82, draft))) == 1700)
  }

  @Test func saysWhenTheSuggestionIsOnlyTheLowestTarget() throws {
    let small = try person(now: 60, age: 120)
    var draft = picking(55, GoalDraft(profile: small))
    #expect(draft.isAtRaisedMinimum)
    expectType("1500", into: &draft, taken: true)
    #expect(!draft.isAtRaisedMinimum)
    #expect(!picking(74, GoalDraft(profile: try person())).isAtRaisedMinimum)
  }

  @Test func startsFromTheGoalBeingWorkedOnAndKeepsItsTarget() throws {
    let current = try GoalPlan(
      profile: person(), goal: #require(Weight(kilograms: 74.5)),
      target: #require(Energy(calories: 1500)))
    let draft = GoalDraft(profile: try person(now: 78), current: current)
    #expect(draft.pick.kilograms == 74)
    #expect(draft.pick.tenth == 5)
    #expect(calories(draft) == 1500)
    #expect(draft.plan == current)
    #expect(draft.difference == "3.5 kg to lose")
    // Another goal weight in the same direction keeps the target until the person changes it.
    #expect(calories(picking(70, draft)) == 1500)
    #expect(picking(70, draft).plan?.start.kilograms == 78)
    let gaining = picking(90, draft)
    #expect(gaining.target == gaining.suggestion?.target)
  }

  @Test(arguments: [(82.0, 70, 70.0), (82.0, 70, 62.0), (60.0, 70, 70.0), (60.0, 70, 75.0)])
  func suggestsNothingOnceTheWeightNowIsAtOrPastTheGoal(
    start: Double, goal: Int, now: Double
  ) throws {
    let current = try GoalPlan(
      profile: person(now: start), goal: #require(Weight(kilograms: Double(goal))),
      target: #require(Energy(calories: 1700)))
    var draft = GoalDraft(profile: try person(now: now), current: current)
    #expect(draft.isGoalMet)
    #expect(draft.suggestion == nil)
    // The saved figure stays, and can still be changed without moving the start.
    #expect(draft.plan == current)
    draft.step(1, in: .calories)
    #expect(draft.plan?.start == current.start)
    #expect(draft.plan?.target.calories == 1750)
  }

  /// Whatever was saved before, a suggestion only ever heads from the weight now to the goal.
  @Test func neverSuggestsAwayFromTheGoal() {
    #expect(
      checkProperty { random in
        // Close weights, so that the weight now is often on either side of the goal, or on it.
        func weight() -> Weight {
          Weight(kilograms: Double(Int.random(in: 700...740, using: &random)) / 10)!
        }
        var then = randomPickedProfile(&random)
        then.height = Height(centimetres: 170)!
        then.weight = weight()
        var now = then
        now.weight = weight()
        let current = try? GoalPlan(profile: then, goal: weight(), target: Rules.lowestTarget)
        var draft = GoalDraft(profile: now, current: current)
        if Bool.random(using: &random) { draft.pick = WeightPick(weight()) }
        guard let goal = draft.pick.weight, let suggestion = draft.suggestion else { return true }
        let losing = TargetCalculator.suggestion(for: now, to: .lose)
        let gaining = TargetCalculator.suggestion(for: now, to: .gain)
        if now.weight.kilograms > goal.kilograms { return suggestion == losing }
        if now.weight.kilograms < goal.kilograms { return suggestion == gaining }
        return false
      })
  }

  @Test func aPlanOfferedIsAlwaysWithinTheRules() {
    #expect(
      checkProperty { random in
        var draft = GoalDraft(profile: randomPickedProfile(&random))
        for _ in 0..<12 {
          // Switching the unit part way through must not break a rule.
          let unit = EnergyUnit.allCases.randomElement(using: &random)!
          switch Int.random(in: 0..<4, using: &random) {
          case 0:
            draft.pick.kilograms = .random(in: AboutYou.weights, using: &random)
          case 1: draft.pick.tenth = draft.pick.tenths.randomElement(using: &random)!
          case 2: draft.step(Bool.random(using: &random) ? 1 : -1, in: unit)
          default:
            let most = Energy.mostPerMeal.figure(in: unit) + 1000
            _ = draft.type(String(Int.random(in: 0...most, using: &random)), in: unit)
          }
          guard let plan = draft.plan else { continue }
          guard plan.target >= Rules.lowestTarget, plan.target <= Rules.highestTarget,
            plan.target == draft.target, plan.goal == draft.pick.weight,
            !plan.isBelowBMIRange(at: draft.profile.height), draft.refusal == nil
          else { return false }
        }
        return true
      })
  }

  @Test func aNewWeightKeepsWhatIsPickedAndTypedAndSuggestsAgain() throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    expectType("2000", into: &draft, taken: true)
    let lighter = try person(now: 80)
    let restarted = draft.update(profile: lighter)
    #expect(!restarted)
    #expect(draft.difference == "6 kg to lose")
    #expect(calories(draft) == 2000)
    #expect(draft.suggestion == TargetCalculator.suggestion(for: lighter, to: .lose))
  }

  @Test func otherDetailsChangedStartTheDraftAgain() throws {
    var draft = picking(74, GoalDraft(profile: try person()))
    let older = try person(age: 41)
    let restarted = draft.update(profile: older)
    #expect(restarted)
    #expect(draft == GoalDraft(profile: older))
  }

  /// Whatever is picked and typed, a weigh-in leaves it, and the rest follows from the new weight.
  @Test func aNewWeightNeverDropsWhatIsPickedOrTyped() {
    #expect(
      checkProperty { random in
        var draft = GoalDraft(profile: randomPickedProfile(&random))
        draft.pick.kilograms = .random(in: AboutYou.weights, using: &random)
        _ = draft.type(String(Int.random(in: 1200...5000, using: &random)), in: .calories)
        var profile = draft.profile
        profile.weight = randomPickedWeight(&random)
        var updated = draft
        updated.update(profile: profile)
        var fresh = GoalDraft(profile: profile)
        fresh.pick = draft.pick
        // A target typed for losing is not carried over to gaining, or the other way.
        let turned =
          draft.direction != nil && updated.direction != nil
          && draft.direction != updated.direction
        return updated.pick == draft.pick && updated.profile == profile
          && updated.suggestion == fresh.suggestion
          && updated.target == (turned ? fresh.target : draft.target)
      })
  }
}
