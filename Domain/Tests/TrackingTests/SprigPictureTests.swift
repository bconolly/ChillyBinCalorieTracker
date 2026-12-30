import TestSupport
import Testing

@testable import Tracking

/// How tall Sprig is in each stage's drawing, from the ground line, and how large its body is
/// drawn. Measured from the drawings, so they change when those do.
private let drawnSizes: [Growth.Stage: (height: Double, body: Double)] = [
  .seed: (100.4, 0.70), .sprout: (111.1, 0.78), .leafy: (126.1, 0.86), .flower: (152.8, 0.93),
  .garden: (164.3, 1),
]

struct SprigPictureTests {
  @Test(arguments: [(0, 0, 0), (1, 1, 0), (12, 12, 0), (13, 12, 1), (100, 12, 88)])
  func showsUpToTwelveItemsAndCountsTheRest(items: Int, shown: Int, more: Int) throws {
    let growth = try garden(items: items)
    #expect(growth.shownGardenItems == shown)
    #expect(growth.moreGardenItems == more)
  }

  @Test(arguments: [
    (0, "Sprig, a seed in its shell"), (4, "Sprig, a sprout"), (18, "Sprig with leaves"),
    (38, "Sprig with a flower"), (64, "Sprig in the garden"),
    (70, "Sprig in the garden with 1 item"), (142, "Sprig in the garden with 13 items"),
  ])
  func saysWhatIsDrawn(points: Int, words: String) throws {
    #expect(try #require(Growth(points: points)).pictureWords == words)
  }

  @Test func standsWithLeavesWhereGrowthIsNotRead() {
    #expect(Growth.standing.stage == .leafy)
    #expect(Growth.standing.progress == 0)
  }

  @Test func neverDrawsSprigSmallerAfterAnyOnePoint() throws {
    for points in 0..<2_000 {
      #expect(try isNoSmaller(points + 1, than: points), "at \(points) points")
    }
  }

  @Test func neverDrawsSprigSmallerAfterAnyGrowth() throws {
    #expect(
      try checkProperty { random in
        let most = Rules.mostGrowthPoints
        let range = Bool.random(using: &random) ? 0...200 : 0...most
        let (one, other) = (
          Int.random(in: range, using: &random), Int.random(in: range, using: &random)
        )
        return try isNoSmaller(max(one, other), than: min(one, other))
      })
  }

  @Test func hasADrawingForEveryStageAndAnyNumberOfItems() throws {
    #expect(
      try checkProperty { random in
        let range = Bool.random(using: &random) ? 0...200 : 0...Rules.mostGrowthPoints
        let growth = try #require(Growth(points: Int.random(in: range, using: &random)))
        return drawnSizes[growth.stage] != nil
          && (0...Rules.gardenPlaces).contains(growth.shownGardenItems)
          && growth.moreGardenItems >= 0
          && growth.shownGardenItems + growth.moreGardenItems == growth.gardenItems
          && (Rules.leastDrawingScale...1).contains(growth.drawingScale)
          && !growth.pictureWords.isEmpty
      })
  }
}

private func garden(items: Int) throws -> Growth {
  let points = Rules.points(toReach: .garden) + items * Rules.pointsPerGardenItem
  return try #require(Growth(points: points))
}

/// Both Sprig's height and its body, as a new stage can add height alone.
private func isNoSmaller(_ later: Int, than earlier: Int) throws -> Bool {
  let (before, after) = try (
    #require(Growth(points: earlier)), #require(Growth(points: later))
  )
  let (old, new) = try (#require(drawnSizes[before.stage]), #require(drawnSizes[after.stage]))
  return after.drawingScale * new.height >= before.drawingScale * old.height
    && after.drawingScale * new.body >= before.drawingScale * old.body
}
