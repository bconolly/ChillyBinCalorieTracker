import Foundation
import TestSupport
import Testing

@testable import Tracking

private func grown(_ points: Int) throws -> Growth {
  try #require(Growth(points: points))
}

private func celebration(
  _ milestone: Milestone = .quarter(2), from before: Int, to after: Int
) throws -> Celebration {
  let change = try GrowthChange(before: grown(before), after: grown(after))
  return try #require(Celebration(milestone: milestone, growth: change))
}

private let headlines: [(Milestone, String, String)] = [
  (
    Milestone.quarter(1), "A quarter of the way!",
    "You’re a quarter of the way to your goal weight."
  ),
  (.quarter(2), "Halfway!", "You’re halfway to your goal weight."),
  (.quarter(3), "Three quarters!", "You’re three quarters of the way to your goal weight."),
  (.goalReached, "You reached your goal!", "Ready for another? Set a new goal."),
]

private let gains: [(Int, Int, String)] = [
  (0, 4, "New: arms and feet."),
  (0, 18, "New: arms, feet and a watering can."),
  (4, 18, "New: a watering can."),
  (18, 64, "New: a flower, a tree and a butterfly."),
  (64, 82, "New: an orange flower, a purple flower and a red flower."),
  (64 + 6 * 10, 64 + 6 * 13, "New: a strawberry, the sun and 1 more thing for the garden."),
  (64 + 6 * 12, 64 + 6 * 15, "New: 3 more things for the garden."),
  (38, 64 + 6, "New: a tree, a butterfly and an orange flower."),
  (19, 21, "Sprig is a little bigger."),
]

struct CelebrationTests {
  @Test func thereIsNothingToCelebrateWithNoMilestone() {
    #expect(Celebration(milestone: nil, growth: nil) == nil)
  }

  @Test(arguments: headlines)
  func saysWhichMilestoneNamingNoFigure(
    milestone: Milestone, headline: String, message: String
  ) throws {
    let celebration = try celebration(milestone, from: 0, to: 4)
    #expect(celebration.headline == headline)
    #expect(celebration.message == message)
    #expect(celebration.asksForNewGoal == (milestone == .goalReached))
  }

  @Test(arguments: gains)
  func saysWhatSprigGained(from: Int, to: Int, words: String) throws {
    let celebration = try celebration(from: from, to: to)
    #expect(celebration.grownWords == "Sprig has grown")
    #expect(celebration.newWords == words)
    let after = try grown(to)
    #expect(celebration.sprig == after)
  }

  @Test func claimsNoGrowthWhereItCannotBeToldOrThereWasNone() throws {
    let unread = try #require(Celebration(milestone: .quarter(1), growth: nil))
    let same = try celebration(from: 38, to: 38)
    for celebration in [unread, same] {
      #expect(celebration.grownWords == nil)
      #expect(celebration.newWords == nil)
    }
    #expect(unread.sprig == .standing)
  }

  /// The names are those the drawings were made under, in the same order, one to each place.
  @Test func namesTheGardensItemsAsTheDrawingsDo() throws {
    struct Drawn: Decodable {
      struct Item: Decodable { let name: String }
      let items: [Item]
    }
    let file = URL(filePath: #filePath).deletingLastPathComponent()
      .appending(path: "../../../docs/plan/mockups/sprig/places.json").standardized
    let drawn = try JSONDecoder().decode(Drawn.self, from: Data(contentsOf: file))
    #expect(drawn.items.count == Rules.gardenPlaces)
    #expect(Growth.gardenItemNames.count == Rules.gardenPlaces)
    for (said, item) in zip(Growth.gardenItemNames, drawn.items) {
      #expect(said.hasSuffix(" \(item.name)"), "\(said)")
    }
  }

  /// Every stage passed and every item gained is told once, in order, and nothing held before is.
  @Test func tellsEverythingGainedOnce() throws {
    #expect(
      try checkProperty { random in
        // Half about the first items, where names give way to a count.
        let one = try grown(.random(in: 0...200, using: &random))
        let other = try randomGrowth(&random)
        let (before, after) = one.points <= other.points ? (one, other) : (other, one)
        let held = Set(named(before))
        let others =
          max(after.gardenItems, Rules.gardenPlaces) - max(before.gardenItems, Rules.gardenPlaces)
        var expected = named(after).filter { !held.contains($0) }
        if others > 0 {
          expected.append("\(others) more \(others == 1 ? "thing" : "things") for the garden")
        }
        return after.gains(since: before) == expected && before.gains(since: before).isEmpty
      })
  }

  /// From a real weigh-in, as far as the words: halfway, then the goal.
  @Test @MainActor func aWeighInPastHalfwayAndThenTheGoalAreEachCelebrated() async throws {
    let store = InMemoryTrackerStore()
    let log = TodayLog(clock: FixedClock(now: instant("2027-01-05T01:00:00Z"), timeZone: .gmt)) {
      store
    }
    let profile = try Profile(
      age: #require(Age(years: 40)), height: #require(Height(centimetres: 172)), gender: .female,
      weight: #require(Weight(kilograms: 82)), activity: .mostlyOnFoot)
    try await log.save(profile)
    try await log.save(
      GoalPlan.planned(
        profile: profile, goal: #require(Weight(kilograms: 74)),
        target: #require(Energy(calories: 2000)), over: nil))

    var told: [[String?]] = []
    for kilograms in [77.0, 74] {
      let result = try await log.record(#require(Weight(kilograms: kilograms)))
      let celebration = try #require(Celebration(result))
      told.append([celebration.headline, celebration.newWords])
    }
    #expect(
      told == [
        ["Halfway!", "New: arms, feet and a watering can."],
        ["You reached your goal!", "New: a flower, a tree and a butterfly."],
      ])
  }
}

/// All that Sprig has that has a name, from the seed, in the order it was gained.
private func named(_ growth: Growth) -> [String] {
  let brought = ["arms", "feet", "a watering can", "a flower", "a tree", "a butterfly"]
  let byStage = [0, 2, 3, 4, 6]
  return Array(brought.prefix(byStage[growth.stage.rawValue]))
    + Growth.gardenItemNames.prefix(growth.gardenItems)
}
