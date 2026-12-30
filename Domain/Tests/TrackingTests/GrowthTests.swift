import TestSupport
import Testing

@testable import Tracking

struct GrowthTests {
  @Test func startsAsASeedWithNothingElse() {
    let growth = Growth()
    #expect(growth.points == 0)
    #expect(growth.stage == .seed)
    #expect(growth.gardenItems == 0)
    #expect(growth.progress == 0)
  }

  @Test(arguments: [
    (Growth.Event.firstMealOfDay, 2), (.dayNearTarget, 1), (.milestone, 4),
  ])
  func addsThePointsOfEachEvent(event: Growth.Event, points: Int) {
    #expect(Growth().after(event).points == points)
  }

  @Test(arguments: [
    (0, Growth.Stage.seed), (3, .seed), (4, .sprout), (17, .sprout), (18, .leafy), (37, .leafy),
    (38, .flower), (63, .flower), (64, .garden), (1000, .garden),
  ])
  func reachesEachStageAtItsTotal(points: Int, stage: Growth.Stage) throws {
    #expect(try grown(points).stage == stage)
  }

  @Test(arguments: [(63, 0), (64, 0), (69, 0), (70, 1), (75, 1), (76, 2), (664, 100)])
  func addsAGardenItemForEverySixPointsInTheGarden(points: Int, items: Int) throws {
    #expect(try grown(points).gardenItems == items)
  }

  /// A milestone before the garden is worth the whole of the stage Sprig is in.
  @Test(arguments: [(3, 7), (4, 18), (20, 40), (63, 89), (64, 82), (69, 87)])
  func addsTheCostOfTheStageOrThreeItemsForAMilestone(from: Int, to: Int) throws {
    #expect(try grown(from).after(.milestone).points == to)
  }

  @Test(arguments: [
    (0, 0.0), (2, 0.5), (4, 0.0), (11, 0.5), (28, 0.5), (51, 0.5), (64, 0.0), (67, 0.5),
    (70, 0.0), (73, 0.5),
  ])
  func measuresProgressTowardsTheNextStageOrItem(points: Int, progress: Double) throws {
    #expect(try grown(points).progress == progress)
  }

  @Test func getsSlightlyBiggerWithEveryPointOfAStage() throws {
    for points in 0..<200 {
      let (now, next) = (try grown(points), try grown(points + 1))
      let isSameSize = now.stage == next.stage && now.gardenItems == next.gardenItems
      #expect(now.progress >= 0 && now.progress < 1)
      #expect(!isSameSize || next.progress > now.progress)
    }
  }

  @Test(arguments: [
    (0, [Growth.PlayAction.wave]), (4, [.wave, .water]), (18, [.wave, .water]),
    (38, [.wave, .water, .smellFlower]), (64, [.wave, .water, .smellFlower, .chaseButterfly]),
  ])
  func offersThePlayActionsOfItsStage(points: Int, actions: [Growth.PlayAction]) throws {
    #expect(try grown(points).playActions == actions)
  }

  @Test(arguments: [Int.min, -1, 1_000_001, Int.max])
  func refusesSavedPointsThatCannotBeRight(points: Int) {
    #expect(Growth(points: points) == nil)
  }

  /// So that what is saved can always be read back.
  @Test(arguments: [Growth.Event.firstMealOfDay, .dayNearTarget, .milestone])
  func stopsAtTheMostPointsThatCanBeSaved(event: Growth.Event) throws {
    let most = try grown(Rules.mostGrowthPoints)
    #expect(most.after(event) == most)
    #expect(try grown(Rules.mostGrowthPoints - 1).after(event) == most)
  }

  @Test func neverLosesPointsAStageOrAnItem() throws {
    #expect(
      try checkProperty { random in
        var growth = try randomGrowth(&random)
        for _ in 0..<Int.random(in: 1...40, using: &random) {
          let next = growth.after(randomEvent(&random))
          guard next.points >= growth.points, next.stage >= growth.stage,
            next.gardenItems >= growth.gardenItems, Growth(points: next.points) == next
          else { return false }
          growth = next
        }
        return true
      })
  }

  @Test func alwaysMovesUpAStageOrAddsThreeItemsForAMilestone() throws {
    #expect(
      try checkProperty { random in
        let before = try randomGrowth(&random)
        let after = before.after(.milestone)
        // Only damaged data gets near the limit, where all that is left is to stop there.
        if after.points == Rules.mostGrowthPoints { return true }
        return before.stage == .garden
          ? after.gardenItems == before.gardenItems + 3 : after.stage > before.stage
      })
  }

  @Test func onlyOffersPlayActionsThatUseSomethingSprigHasAndKeepsThem() throws {
    #expect(
      try checkProperty { random in
        let before = try randomGrowth(&random)
        let after = before.after(randomEvent(&random))
        return !before.playActions.isEmpty
          && before.playActions.allSatisfy { $0.earliestStage <= before.stage }
          && Set(after.playActions).isSuperset(of: before.playActions)
      })
  }
}

private func grown(_ points: Int) throws -> Growth {
  try #require(Growth(points: points))
}

/// Mostly in the stages and the early garden, where things change, and sometimes anywhere at all.
private func randomGrowth(_ random: inout SeededGenerator) throws -> Growth {
  let most = Rules.mostGrowthPoints
  let ranges = [0...100, 0...100, 0...most, (most - 100)...most]
  return try grown(Int.random(in: ranges.randomElement(using: &random)!, using: &random))
}

private func randomEvent(_ random: inout SeededGenerator) -> Growth.Event {
  [.firstMealOfDay, .dayNearTarget, .milestone].randomElement(using: &random)!
}
