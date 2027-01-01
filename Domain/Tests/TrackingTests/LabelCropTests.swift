import TestSupport
import Testing
import Tracking

private func piece(_ left: Double, _ top: Double, _ width: Double, _ height: Double) -> LabelPiece {
  LabelPiece("kJ", left: left, top: top, width: width, height: height)
}

private func isInThePicture(_ crop: LabelCrop) -> Bool {
  crop.left >= 0 && crop.top >= 0 && crop.width > 0 && crop.height > 0
    && crop.left + crop.width <= 1 + 1e-9 && crop.top + crop.height <= 1 + 1e-9
}

/// Whether what of `piece` is in the picture, if anything, is in the crop.
private func holds(_ crop: LabelCrop, _ piece: LabelPiece) -> Bool {
  let values = [piece.left, piece.top, piece.width, piece.height]
  guard values.allSatisfy(\.isFinite), piece.width > 0, piece.height > 0,
    piece.left < 1, piece.left + piece.width > 0, piece.top < 1, piece.top + piece.height > 0
  else { return true }
  return crop.left <= max(piece.left, 0) && crop.top <= max(piece.top, 0)
    && crop.left + crop.width >= min(piece.left + piece.width, 1) - 1e-9
    && crop.top + crop.height >= min(piece.top + piece.height, 1) - 1e-9
}

/// Pieces of these words down the left of a picture, a row each.
private func column(_ words: [String]) -> [LabelPiece] {
  words.enumerated().map { row, text in
    LabelPiece(text, left: 0.2, top: 0.2 + Double(row) * 0.1, width: 0.25, height: 0.05)
  }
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
        return isInThePicture(crop) && pieces.allSatisfy { holds(crop, $0) }
      })
  }

  @Test func cutsToThePanelsWordsAlone() {
    let other = LabelPiece("Crunchy clusters", left: 0.7, top: 0, width: 0.3, height: 0.1)
    let crop = LabelCrop.panel(
      of: column(["NUTRITION INFORMATION", "Energy", "Protein"]) + [other])
    #expect(abs(crop.left - 0.16) < 1e-9)
    #expect(abs(crop.top - 0.17) < 1e-9)
    #expect(abs(crop.width - 0.33) < 1e-9)
    #expect(abs(crop.height - 0.31) < 1e-9)
  }

  @Test func isTheWholePictureWithTooFewPanelWords() {
    #expect(LabelCrop.panel(of: column(["Energy", "Protein", "Crunchy clusters"])) == .whole)
    #expect(LabelCrop.panel(of: []) == .whole)
  }

  @Test(arguments: [
    ["NUTRITION INFORMATION", "Energy", "Protein"], ["Servings per pack", "1050kJ", "Fat, total"],
    ["CARBOHYDRATE", "- Sugars 2 g", "Fat 250 Cal"], ["Per 100 g", "SODIUM", "ENERGY"],
    ["NUTRITION INFORMATION", "Energy 850 kJ Protein 5 g Fat 3 g"],
    // The names of the nutrients can be lost where the headings are read.
    ["NUTRITION INFORMATION", "Per 100 g", "2081 kJ"],
    ["Serving size: 55 mL", "Per serving 12 kJ"],
    // A camera can take the noughts for letters.
    ["Energy", "Protein", "Per 1OO g"], ["Serve size 55 mL", "Per serving 12 kJ"],
  ])
  func showsAPanel(words: [String]) {
    #expect(LabelCrop.showsPanel(column(words)))
  }

  @Test(arguments: [
    // No energy among them.
    ["Nutrition", "Protein", "Sugar"], ["Served with fat chips", "Carbonara", "Per 100 guests"],
    // Too few.
    ["Energy", "Protein"],
    // Only inside other words.
    ["Buffet table", "Fatigue", "Deserve", "Energy"], ["Calendar", "Nutmeg", "Super 100", "kJ"],
    // Menus.
    ["Cheeseburger 2100 kJ", "Fries 1500 kJ", "Shake 1800 kJ"],
    ["Serves 2", "Served with chips", "3200 kJ"],
    ["Protein pancakes 650 Cal", "Served with fries 400 Cal", "Served with salad"],
    // One nutrient, or one heading, however often and by whatever names.
    ["Fat 3 g", "Saturated fats", "Energy"], ["Per serve 900 kJ", "Per serving 1200 kJ"],
    // "Per 100" of something that is not weighed or measured.
    ["Per 100 guests", "Protein", "kJ"],
  ])
  func showsNoPanel(words: [String]) {
    #expect(!LabelCrop.showsPanel(column(words)))
  }

  @Test func keepsTheCropInThePictureAndRoundEveryPanelWord() {
    let places = [-1, 0, 0.02, 0.3, 0.5, 0.97, 1, 1e308, .infinity, -.infinity, .nan]
    let words = ["Energy", "Protein", "kJ", "per 100 g", "Servings", "Crunchy", "", "9"]
    var cut = 0
    #expect(
      checkProperty(cases: 2000) { random in
        func any() -> Double {
          Bool.random(using: &random)
            ? places.randomElement(using: &random)! : .random(in: -0.5...1.5, using: &random)
        }
        let pieces = (0..<Int.random(in: 0...8, using: &random)).map { _ in
          LabelPiece(
            words.randomElement(using: &random)!, left: any(), top: any(), width: any(),
            height: any())
        }
        let crop = LabelCrop.panel(of: pieces)
        cut += crop == .whole ? 0 : 1
        _ = LabelCrop.showsPanel(pieces)
        return isInThePicture(crop)
          && (crop == .whole
            || pieces.filter { !["Crunchy", "", "9"].contains($0.text) }
              .allSatisfy { holds(crop, $0) })
      })
    #expect(cut > 100)
  }

  @Test func countsAPanelsSignsOnceInAnyOrder() {
    let words = [
      "Energy", "850 kJ", "Protein", "Fat", "Saturated", "NUTRITION", "Per 100 g", "Per serve",
      "Serving size", "Served with salad", "",
    ]
    var shown = 0
    #expect(
      checkProperty(cases: 2000) { random in
        let some = (0..<Int.random(in: 0...5, using: &random)).map { _ in
          words.randomElement(using: &random)!
        }
        let isShown = LabelCrop.showsPanel(column(some))
        shown += isShown ? 1 : 0
        return LabelCrop.showsPanel(column((some + some).shuffled(using: &random))) == isShown
      })
    #expect(shown > 100)
  }
}
