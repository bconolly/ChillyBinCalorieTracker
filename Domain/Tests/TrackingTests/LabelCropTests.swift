import TestSupport
import Testing
import Tracking

private func piece(_ left: Double, _ top: Double, _ width: Double, _ height: Double) -> LabelPiece {
  LabelPiece("kJ", left: left, top: top, width: width, height: height)
}

struct LabelCropTests {
  @Test func isTheWholePictureWithNoWords() {
    #expect(LabelCrop([]) == .whole)
    #expect(LabelCrop([piece(.nan, 0, 1, 1), piece(2, 2, 0.1, 0.1)]) == .whole)
  }

  @Test func holdsTheWordsWithAMarginAbout() {
    let crop = LabelCrop([piece(0.25, 0.5, 0.125, 0.0625), piece(0.5, 0.625, 0.25, 0.125)])
    #expect(abs(crop.left - 0.2) < 1e-9)
    #expect(abs(crop.top - 0.45) < 1e-9)
    #expect(abs(crop.width - 0.6) < 1e-9)
    #expect(abs(crop.height - 0.35) < 1e-9)
  }

  @Test func staysInThePictureAndKeepsEveryWordThatIsInIt() {
    let places = [-1, 0, 0.02, 0.3, 0.5, 0.97, 1, 1e308, .infinity, -.infinity, .nan]
    #expect(
      checkProperty(cases: 1000) { random in
        func any() -> Double {
          Bool.random(using: &random)
            ? places.randomElement(using: &random)! : .random(in: -0.5...1.5, using: &random)
        }
        let pieces = (0..<Int.random(in: 0...6, using: &random)).map { _ in
          piece(any(), any(), any(), any())
        }
        let crop = LabelCrop(pieces)
        let (right, bottom) = (crop.left + crop.width, crop.top + crop.height)
        let isInside =
          crop.left >= 0 && crop.top >= 0 && crop.width > 0 && crop.height > 0
          && right <= 1 + 1e-9 && bottom <= 1 + 1e-9
        return isInside
          && pieces.allSatisfy { piece in
            let values = [piece.left, piece.top, piece.width, piece.height]
            guard values.allSatisfy(\.isFinite), piece.width > 0, piece.height > 0,
              piece.left < 1, piece.left + piece.width > 0, piece.top < 1,
              piece.top + piece.height > 0
            else { return true }
            return crop.left <= max(piece.left, 0) && crop.top <= max(piece.top, 0)
              && right >= min(piece.left + piece.width, 1) - 1e-9
              && bottom >= min(piece.top + piece.height, 1) - 1e-9
          }
      })
  }
}
