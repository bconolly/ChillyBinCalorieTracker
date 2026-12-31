import TestSupport
import Testing
import Tracking

private func size(_ width: Int, _ height: Int) -> PictureSize {
  PictureSize(width: width, height: height)
}

@Suite struct PictureSizeTests {
  @Test func theLargestThatIsKeptWholeIsAskedFor() {
    let offered = [size(8064, 6048), size(4032, 3024), size(5712, 4284), size(2016, 1512)]
    #expect(PictureSize.best(of: offered) == size(4032, 3024))
  }

  @Test func theSmallestIsAskedForWhenAllAreLargerThanIsRead() {
    #expect(PictureSize.best(of: [size(8064, 6048), size(5712, 4284)]) == size(5712, 4284))
  }

  @Test func noneOfNone() {
    #expect(PictureSize.best(of: []) == nil)
  }

  @Test func itIsOneOfThoseOfferedAndNoneWithinTheLimitIsLarger() {
    let holds = checkProperty { random in
      let offered = (0..<Int.random(in: 1...6, using: &random)).map { _ in
        size(Int.random(in: 1...9000, using: &random), Int.random(in: 1...9000, using: &random))
      }
      guard let best = PictureSize.best(of: offered), offered.contains(best) else { return false }
      let within = offered.filter { $0.longestSide <= Rules.longestPictureSide }
      if within.isEmpty { return offered.allSatisfy { $0.area >= best.area } }
      return within.contains(best) && within.allSatisfy { $0.area <= best.area }
    }
    #expect(holds)
  }
}
