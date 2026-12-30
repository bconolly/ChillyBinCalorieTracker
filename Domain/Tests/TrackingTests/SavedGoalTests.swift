import TestSupport
import Testing

@testable import Tracking

private func kilos(_ kilograms: Double) throws -> Weight {
  try #require(Weight(kilograms: kilograms))
}

private func person(_ now: Double = 82, height: Double = 170) throws -> Profile {
  try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: height)), gender: .female,
    weight: kilos(now), activity: .mostlySitting)
}

struct GoalWeightTests {
  @Test func saysTheDirectionAndRefusesTheWeightBeforeThereIsATarget() throws {
    let profile = try person()
    #expect(try GoalPlan.direction(from: profile, to: kilos(74)) == .lose)
    #expect(try GoalPlan.direction(from: profile, to: kilos(90)) == .gain)
    #expect(throws: GoalPlan.Refusal.sameAsWeightNow) {
      try GoalPlan.direction(from: profile, to: kilos(82.04))
    }
    #expect(throws: GoalPlan.Refusal.belowBMIRange) {
      try GoalPlan.direction(from: profile, to: kilos(53))
    }
  }

  @Test func keepsTheWeightsItChecked() throws {
    let plan = try GoalPlan(
      profile: person(82.04), goal: kilos(73.96), target: Rules.lowestTarget)
    #expect(plan.start.kilograms == 82)
    #expect(plan.goal.kilograms == 74)
  }

  @Test func saysWhenCorrectedDetailsPutTheGoalBelowTheRange() throws {
    let plan = try GoalPlan(profile: person(), goal: kilos(60), target: Rules.lowestTarget)
    #expect(try !plan.isBelowBMIRange(at: person().height))
    #expect(try plan.isBelowBMIRange(at: person(height: 200).height))
  }

  @Test func changingOnlyTheTargetKeepsTheStartEvenAtTheGoalWeight() throws {
    let old = try GoalPlan(profile: person(), goal: kilos(74), target: Rules.lowestTarget)
    let higher = try #require(Energy(calories: 1500))
    let new = try GoalPlan.planned(
      profile: person(74), goal: old.goal, target: higher, over: old)
    #expect(new.start == old.start)
    #expect(new.target == higher)
    #expect(throws: GoalPlan.Refusal.belowBMIRange) {
      try GoalPlan.planned(
        profile: person(height: 230), goal: old.goal, target: higher, over: old)
    }
  }

  @Test func saysHowFarThereIsToGo() throws {
    #expect(try GoalDirection.lose.toGo(from: kilos(82), to: kilos(74)) == "8 kg to lose")
    #expect(try GoalDirection.gain.toGo(from: kilos(60), to: kilos(62.5)) == "2.5 kg to gain")
    #expect(try GoalDirection.lose.toGo(from: kilos(74.04), to: kilos(74)) == "At your goal weight")
    #expect(
      try GoalDirection.lose.toGo(from: kilos(66), to: kilos(74)) == "8 kg below your goal weight")
    #expect(try GoalDirection.gain.toGo(from: kilos(62), to: kilos(62)) == "At your goal weight")
    #expect(
      try GoalDirection.gain.toGo(from: kilos(65), to: kilos(62.5))
        == "2.5 kg above your goal weight")
  }
}

struct GoalRecordTests {
  private func active() throws -> Goal {
    try .active(
      GoalPlan(profile: person(), goal: kilos(74), target: Rules.lowestTarget), quarters: 2)
  }

  @Test func whatIsSavedReadsBackTheSame() throws {
    #expect(
      try checkProperty { random in
        let goal = randomGoal(&random)
        return try GoalRecord(goal)?.checked() == goal
      })
  }

  @Test func thereIsNothingToSaveWithoutAGoal() {
    #expect(GoalRecord(.notSet) == nil)
  }

  @Test(arguments: [
    "start", "goal", "same", "low", "high", "negative", "quarters", "fewer", "state",
  ])
  func aValueThatFailsTheChecksIsRefused(field: String) throws {
    var record = try #require(GoalRecord(active()))
    switch field {
    case "start": record.startKilograms = .nan
    case "goal": record.goalKilograms = 0
    case "same": record.goalKilograms = record.startKilograms
    case "low": record.targetKilojoules = Rules.lowestTarget.kilojoules - 1
    case "high": record.targetKilojoules = .max
    case "negative": record.targetKilojoules = -1
    case "quarters": record.quarters = 4
    case "fewer": record.quarters = -1
    default: record.state = "other"
    }
    #expect(throws: StoreError.unreadableData) { try record.checked() }
  }
}
