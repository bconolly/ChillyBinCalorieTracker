import TestSupport
import Testing
import Tracking

struct EnergyUnitTests {
  @Test func showsTheSameEnergyInEitherUnit() throws {
    let energy = try #require(Energy(calories: 1240))
    #expect(energy.text(in: .calories) == "1,240 Cal")
    #expect(energy.text(in: .kilojoules) == "5,188 kJ")
    #expect(energy.spoken(in: .calories) == "1,240 calories")
    #expect(energy.spoken(in: .kilojoules) == "5,188 kilojoules")
  }

  @Test(arguments: EnergyUnit.allCases)
  func readsBackWhatItShowsInTheSameUnit(unit: EnergyUnit) {
    #expect(
      checkProperty { random in
        let most = Energy.mostPerMeal.figure(in: unit)
        let figure = Int.random(in: 0...most, using: &random)
        guard let typed = Energy(typed: String(figure), in: unit) else { return false }
        return typed.figure(in: unit) == figure
          && Energy(typed: typed.figureText(in: unit), in: unit) == typed
      })
  }

  /// A refusal quotes these, so typing what it says has to be taken.
  @Test(arguments: EnergyUnit.allCases)
  func theLimitsAreTheSameEnergyInBothUnitsAndCanBeTypedAsShown(unit: EnergyUnit) throws {
    for limit in [Energy.mostPerMeal, Rules.lowestTarget, Rules.highestTarget] {
      #expect(Energy(typed: limit.figureText(in: unit), in: unit) == limit)
    }
    let over = String(Energy.mostPerMeal.figure(in: unit) + 1)
    #expect(Energy(typed: over, in: unit) == nil)
  }

  @Test(arguments: EnergyUnit.allCases)
  func aTargetStepDownAndUpLandsBackInEitherUnit(unit: EnergyUnit) throws {
    let profile = try #require(AboutYouTests.complete().profile)
    var draft = GoalDraft(profile: profile)
    draft.pick.kilograms = Int(profile.weight.kilograms) - 5
    let suggested = try #require(draft.target)
    draft.step(-1, in: unit)
    #expect(
      draft.target?.figure(in: unit) == suggested.figure(in: unit) - Rules.targetStep(in: unit))
    draft.step(1, in: unit)
    #expect(draft.target == suggested)
  }

  @Test(arguments: [(EnergyUnit.calories, 1046), (.kilojoules, 250)])
  func aFigureInAUnitIsThatEnergy(unit: EnergyUnit, kilojoules: Int) {
    #expect(Energy(figure: 250, in: unit)?.kilojoules == kilojoules)
    #expect(Energy(figure: -1, in: unit) == nil)
  }

  @Test func theStepInKilojoulesIsARoundFigure() {
    #expect(Rules.targetStep(in: .calories) == 50)
    #expect(Rules.targetStep(in: .kilojoules) == 200)
  }

  @Test func aTypedTargetAndMealAreReadInTheUnitShown() throws {
    let profile = try #require(AboutYouTests.complete().profile)
    var draft = GoalDraft(profile: profile)
    draft.pick.kilograms = Int(profile.weight.kilograms) - 5
    let taken = draft.type("8,400", in: .kilojoules)
    #expect(taken)
    #expect(draft.target?.kilojoules == 8400)

    var typed = TypedMeal(unit: .kilojoules)
    typed.name = "Toast"
    typed.energy = "1046"
    let noon = FixedClock(
      now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))
    #expect(try typed.meal(clock: noon, logged: []).energy.kilojoules == 1046)
  }
}
