import TestSupport
import Testing

@testable import Tracking

struct TargetCalculatorTests {
  /// Each worked by hand: 10 x kg + 6.25 x cm - 5 x age, then +5 or -161, times the activity
  /// level, minus 500 or plus 300, to the nearest 50.
  @Test(arguments: [
    // 1,370.25 x 1.4 = 1,918.35
    (Gender.female, 40, 70.0, 165.0, ActivityLevel.mostlySitting, 1400, 2200, 1918),
    // 1,376.5 x 1.6 = 2,202.4
    (.female, 25, 60, 170, .someWalkingAndStanding, 1700, 2500, 2202),
    // 1,780 x 1.8 = 3,204
    (.male, 30, 80, 180, .mostlyOnFoot, 2700, 3500, 3204),
    // 1,848.75 x 2.0 = 3,697.5
    (.male, 50, 100, 175, .heavyWorkOrVeryActive, 3200, 4000, 3698),
    // 1,612.5 x 2.0 = 3,225, so both targets are exactly halfway and go up.
    (.male, 30, 69.5, 170, .heavyWorkOrVeryActive, 2750, 3550, 3225),
    // 1,375 x 1.4 = 1,925, halfway again, at a level that is not a whole number.
    (.male, 18, 46, 160, .mostlySitting, 1450, 2250, 1925),
  ])
  func matchesTheWorkedExample(
    gender: Gender, age: Int, kilograms: Double, centimetres: Double, activity: ActivityLevel,
    lose: Int, gain: Int, maintenance: Int
  ) throws {
    let profile = try profile(gender, age, kilograms, centimetres, activity)
    for (direction, calories) in [(GoalDirection.lose, lose), (.gain, gain)] {
      let suggestion = try #require(TargetCalculator.suggestion(for: profile, to: direction))
      #expect(suggestion.target.calories == calories)
      #expect(suggestion.maintenance.calories == maintenance)
      #expect(!suggestion.raisedToMinimum)
    }
  }

  /// 851.5 x 1.4 = 1,192.1, so the lowest target is above what she already uses in a day.
  @Test func saysWhenTheMinimumLeavesNothingToLose() throws {
    let profile = try profile(.female, 75, 45, 150, .mostlySitting)
    let suggestion = try #require(TargetCalculator.suggestion(for: profile, to: .lose))
    #expect(suggestion.target == Rules.lowestTarget)
    #expect(suggestion.target.calories == 1200)
    #expect(suggestion.raisedToMinimum)
    #expect(suggestion.maintenance.calories == 1192)
  }

  /// 50 kg: 1,170.25 x 1.4 - 500 = 1,138.35, to 1,150. 54 kg: 1,210.25 x 1.4 - 500 = 1,194.35,
  /// which is 1,200 once rounded, so nothing is raised.
  @Test(arguments: [(50.0, true), (54, false)])
  func saysRaisedOnlyWhenTheRoundedFigureWasLower(kilograms: Double, raised: Bool) throws {
    let profile = try profile(.female, 40, kilograms, 165, .mostlySitting)
    let suggestion = try #require(TargetCalculator.suggestion(for: profile, to: .lose))
    #expect(suggestion.target == Rules.lowestTarget)
    #expect(suggestion.raisedToMinimum == raised)
  }

  @Test(arguments: [GoalDirection.lose, .gain])
  func suggestsNothingWithoutAGender(direction: GoalDirection) throws {
    let profile = try profile(.preferNotToSay, 40, 70, 165, .mostlySitting)
    #expect(TargetCalculator.suggestion(for: profile, to: direction) == nil)
  }

  @Test func neverBelowTheMinimum() {
    #expect(
      checkProperty { random in
        let profile = randomProfile(&random)
        return [GoalDirection.lose, .gain].allSatisfy { direction in
          guard let suggestion = TargetCalculator.suggestion(for: profile, to: direction) else {
            return false
          }
          return suggestion.target >= Rules.lowestTarget
            && suggestion.target.calories % 50 == 0
            && (!suggestion.raisedToMinimum || suggestion.target == Rules.lowestTarget)
        }
      })
  }

  @Test func moreActivityNeverLowersIt() {
    #expect(
      checkProperty { random in
        var profile = randomProfile(&random)
        let direction = Bool.random(using: &random) ? GoalDirection.lose : .gain
        let targets = ActivityLevel.allCases.compactMap { activity in
          profile.activity = activity
          return TargetCalculator.suggestion(for: profile, to: direction)?.target
        }
        return targets.count == 4 && targets == targets.sorted()
      })
  }

  @Test func losingIsNeverAboveGaining() {
    #expect(
      checkProperty { random in
        let profile = randomProfile(&random)
        guard let lose = TargetCalculator.suggestion(for: profile, to: .lose),
          let gain = TargetCalculator.suggestion(for: profile, to: .gain)
        else { return false }
        return lose.target <= gain.target
      })
  }
}

struct ProfileInputTests {
  @Test func acceptsOnlyAdultsOfAPlausibleAge() {
    #expect(Age(years: 18)?.years == 18)
    #expect(Age(years: 120)?.years == 120)
    for years in [17, 121, 0, -40, Int.min, Int.max] {
      #expect(Age(years: years) == nil)
    }
  }

  @Test func acceptsOnlyPlausibleHeightsAndWeights() {
    #expect(Height(centimetres: 90)?.centimetres == 90)
    #expect(Height(centimetres: 250)?.centimetres == 250)
    #expect(Weight(kilograms: 25)?.kilograms == 25)
    #expect(Weight(kilograms: 350)?.kilograms == 350)
    let never: [Double] = [.nan, .signalingNaN, .infinity, -.infinity, .greatestFiniteMagnitude, 0]
    for number in never + [-70, 89.9, 250.1] {
      #expect(Height(centimetres: number) == nil)
    }
    for number in never + [-70, 24.9, 350.1] {
      #expect(Weight(kilograms: number) == nil)
    }
  }

  @Test func anyNumberAtAllIsHeldInRangeOrRefused() {
    #expect(
      checkProperty { random in
        let number = Double(bitPattern: random.next())
        let height = Height(centimetres: number)
        let weight = Weight(kilograms: number)
        return height?.centimetres == (Rules.heights.contains(number) ? number : nil)
          && weight?.kilograms == (Rules.weights.contains(number) ? number : nil)
      })
  }
}

private func profile(
  _ gender: Gender, _ age: Int, _ kilograms: Double, _ centimetres: Double,
  _ activity: ActivityLevel
) throws -> Profile {
  try Profile(
    age: #require(Age(years: age)), height: #require(Height(centimetres: centimetres)),
    gender: gender, weight: #require(Weight(kilograms: kilograms)), activity: activity)
}

/// Anyone who can be given a suggestion, over the whole of every range.
private func randomProfile(_ random: inout SeededGenerator) -> Profile {
  Profile(
    age: Age(years: .random(in: Rules.ages, using: &random))!,
    height: Height(centimetres: .random(in: Rules.heights, using: &random))!,
    gender: Bool.random(using: &random) ? .female : .male,
    weight: Weight(kilograms: .random(in: Rules.weights, using: &random))!,
    activity: ActivityLevel.allCases.randomElement(using: &random)!)
}
