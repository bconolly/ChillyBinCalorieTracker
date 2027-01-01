import TestSupport
import Testing

@testable import Tracking

private func answer(
  shows: Bool = true, first: String = "Per serve", second: String = "Per 100 g",
  size: String = "30 g", serving: String = "none", hundred: String = "none"
) -> LabelAnswer {
  LabelAnswer(
    showsEnergy: shows, firstColumn: first, secondColumn: second, servingSize: size,
    energyPerServing: serving, energyPer100: hundred)
}

private func offered(_ figure: Int, _ basis: LabelReading.Basis) -> LabelReading.Offered {
  LabelReading.Offered(energy: kilojoules(figure), basis: basis, needsChecking: true)
}

private func grams(_ figure: Int) -> LabelAmount { LabelAmount(tenths: figure * 10, unit: .grams) }

private func millilitres(_ figure: Int) -> LabelAmount {
  LabelAmount(tenths: figure * 10, unit: .millilitres)
}

struct LabelAnswerTests {
  @Test(arguments: [
    ("16 kJ", 16), ("850kJ", 850), ("1,050 kJ", 1050), ("388 kJ (93 Cal)", 388),
    ("38 kJ (9.1 Cal)", 38), ("108 Cal", 452), ("203 Cal / 850 kJ", 850), ("0 kJ", 0),
    ("83600 kJ", 83_600), ("|850 kJ|", 850), ("| 850 kJ |", 850), ("850 kJ.", 850),
    ("850 kJ, 203 Cal", 850), ("850 kJ,203 Cal.", 850), ("(203 Cal), 850 kJ", 850),
  ])
  func readsAFigureWithItsUnit(text: String, figure: Int) {
    #expect(LabelReading(answer(serving: text)).offered == offered(figure, .serving))
  }

  @Test(arguments: [
    "Less than 1 kJ", "<1 kJ", "-5 kJ", ".5 kJ", "none", "", " none", "9%", "9 %", "203",
    "kJ 850", "1 050 kJ", "10,5 kJ", "850 kJ 900 kJ", "200 Cal 300 Cal", "850 kJ (93 Cal)",
    "850 kJ 10%", "l050 kJ", "85O kJ", "i kJ", ",5 kJ", "850 kJ, .5 Cal", "850 kJ, 900 kJ",
    "(.5 kJ)", "/ ,5 kJ", "30 g",
    "83700 kJ", "99999999999999999999 kJ", "energy",
  ])
  func givesNoFigureForWhatIsNotOne(text: String) {
    // Each column on its own, as one figure in both is dropped for that alone.
    #expect(LabelReading(answer(serving: text)).offered == nil)
    #expect(LabelReading(answer(hundred: text)).offered == nil)
  }

  @Test func offersPerServingAndElsePer100() {
    let both = LabelReading(answer(serving: "636 kJ", hundred: "2119 kJ"))
    #expect(both.offered == offered(636, .serving))
    #expect(both.per100 == kilojoules(2119))
    #expect(both.servingSize == grams(30))
    #expect(both.per100Unit == .grams)
    let hundred = LabelReading(answer(serving: "122", hundred: "490 kJ"))
    #expect(hundred.offered == offered(490, .per100))
    #expect(hundred.perServing == nil)
  }

  @Test func offersPerServingThoughTheColumnsDisagree() {
    let reading = LabelReading(answer(serving: "7,392 kJ", hundred: "2240 kJ"))
    #expect(reading.offered == offered(7392, .serving))
  }

  @Test(arguments: ["0 kJ", "3701 kJ"])
  func givesNoPer100OutOfRange(text: String) {
    let reading = LabelReading(answer(hundred: text))
    #expect(reading.per100 == nil)
    #expect(reading.offered == nil)
  }

  /// With a serve that is not 100, the two columns cannot hold one figure, so one was copied
  /// from the other, and which is not known.
  @Test func offersNothingWhenOneFigureFillsBothColumns() {
    let copied = LabelReading(answer(size: "40 g", serving: "1610 kJ", hundred: "1610 kJ"))
    #expect(copied.offered == nil)
    #expect(copied.perServing == nil && copied.per100 == nil)
    // The same where it is too much to be per 100.
    let tooMuch = LabelReading(answer(size: "40 g", serving: "5000 kJ", hundred: "5000 kJ"))
    #expect(tooMuch.offered == nil)
    for size in ["100 g", "none"] {
      let reading = LabelReading(answer(size: size, serving: "1610 kJ", hundred: "1610 kJ"))
      #expect(reading.offered == offered(1610, .serving))
    }
  }

  @Test func givesNothingWhenNoEnergyIsShown() {
    let reading = LabelReading(answer(shows: false, serving: "636 kJ", hundred: "2119 kJ"))
    #expect(reading.offered == nil)
    #expect(reading.servingSize == nil && reading.perServing == nil && reading.per100 == nil)
    #expect(reading.per100Unit == nil)
  }

  @Test func readsTheServingSize() {
    func size(_ text: String) -> LabelAmount? { LabelReading(answer(size: text)).servingSize }
    #expect(size("30 g") == grams(30))
    #expect(size("375mL") == millilitres(375))
    #expect(size("250 mL (1 can)") == millilitres(250))
    #expect(size("1 can (375 mL)") == millilitres(375))
    #expect(size("2 biscuits (35 g)") == grams(35))
    for text in ["9", "none", "", "0 g", "10001 g", "30 g or 45 g", "1 can"] {
      #expect(size(text) == nil, "\(text)")
    }
  }

  @Test(arguments: [
    ("Per Serving", "Per 100 mL", LabelAmount.Unit?.some(.millilitres)),
    ("AVG QTY PER 100 g", "none", .grams), ("Per 100 g", "Per 100 mL", nil),
    ("Per Serve", "Per 30 g", nil), ("Energy", "per100", nil),
  ])
  func takesThePer100UnitFromTheHeadings(first: String, second: String, unit: LabelAmount.Unit?) {
    #expect(LabelReading(answer(first: first, second: second)).per100Unit == unit)
  }

  @Test func leavesATooLongStringUnreadAndUncut() {
    let padding = String(repeating: " ", count: Rules.longestLabelAnswer)
    let reading = LabelReading(
      answer(
        first: "Per 100 g" + padding, second: "none", size: "30 g" + padding,
        serving: "636 kJ" + padding, hundred: "2119 kJ"))
    #expect(reading.offered == offered(2119, .per100))
    #expect(reading.servingSize == nil && reading.per100Unit == nil)
  }

  private static let parts = [
    "0", "1", "9", "99999999999999999999", "3701", ",", ".", " ", "kJ", "Cal", "%", "g", "mL",
    "none", "less than", "<", "-", "(", ")", "/", "per ", "100", "\u{0}", "\u{301}", "\u{202E}",
    "\u{FF15}", "\u{0665}", "\u{212A}J", "İ", "👩‍👩‍👧", "l", "O", "|", "850 kJ", "4,000 kJ", "90000 Cal",
    "30 g", "per 100 g",
  ]

  private static func text(_ random: inout SeededGenerator) -> String {
    func part(_ random: inout SeededGenerator) -> String {
      Bool.random(using: &random)
        ? parts.randomElement(using: &random)!
        : String(Unicode.Scalar(UInt32.random(in: 0...0x2FFFF, using: &random)) ?? "5")
    }
    // Often short, so that many are read.
    let most = [1, 1, 2, 12].randomElement(using: &random)!
    return (0..<Int.random(in: 1...most, using: &random)).map { _ in part(&random) }.joined()
  }

  @Test func neverGivesAFigureOutOfRangeOrOneThatNeedsNoCheck() {
    var offers = 0
    #expect(
      checkProperty(cases: 10_000) { random in
        let reading = LabelReading(
          answer(
            first: Self.text(&random), second: Self.text(&random), size: Self.text(&random),
            serving: Self.text(&random), hundred: Self.text(&random)))
        offers += reading.offered == nil ? 0 : 1
        let figures = [reading.perServing, reading.per100, reading.offered?.energy]
        return reading.offered?.needsChecking != false
          && figures.allSatisfy { $0?.fitsAMeal ?? true }
          && reading.per100.map { $0 > .zero && $0 <= Rules.mostEnergyPer100g } ?? true
          && reading.servingSize.map { Rules.serveTenths.contains($0.tenths) } ?? true
      })
    #expect(offers > 100)
  }

  @Test func neverTakesAPercentageOrAFigureWithNoUnit() {
    #expect(
      checkProperty(cases: 2000) { random in
        let number = Int.random(in: 0...100_000, using: &random)
        let written = [number.groupedText, String(number), "\(number).\(number % 10)"]
          .randomElement(using: &random)!
        let text = written + ["", "%", " %", " g", " mg"].randomElement(using: &random)!
        return LabelReading(answer(serving: text)).offered == nil
          && LabelReading(answer(hundred: text)).offered == nil
      })
  }

  @Test func readsAPrintedFigureBackToItself() {
    #expect(
      checkProperty(cases: 2000) { random in
        let unit = EnergyUnit.allCases.randomElement(using: &random)!
        let most = Energy.mostPerMeal.figure(in: unit)
        let figure = Int.random(in: 0...most, using: &random)
        let number = Bool.random(using: &random) ? figure.groupedText : String(figure)
        let space = ["", " "].randomElement(using: &random)!
        let read = LabelReading(answer(serving: number + space + unit.symbol)).offered
        return read?.energy == Energy(figure: figure, in: unit) && read?.needsChecking == true
      })
  }
}
