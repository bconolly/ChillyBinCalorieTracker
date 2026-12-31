import Testing

@testable import Tracking

private let cells: [String?] = ["Energy", "1050 kJ (251 Cal)", "1750 kJ (418 Cal)"]

/// Which heading a figure is under, and how its unit is given.
struct LabelColumnsTests {
  @Test(arguments: ["Less than 5 g sugar per 100 g", "Contains 5 g protein per serve"])
  func aNoteAboveThePanelIsNotAHeading(note: String) {
    let panel = LabelReading(table([[note], [nil, "Per serve", "Per 100 g"], cells]))
    #expect(panel.perServing == kilojoules(1050))
    #expect(panel.per100 == kilojoules(1750))
    let lost = LabelReading(table([[note], ["Energy", "1050 kJ (251 Cal)"]]))
    #expect(lost.offered == nil)
  }

  @Test func aFigureUnderNoHeadingIsNotGivenOne() {
    let reading = LabelReading(table([[nil, nil, "Per 100 g"], ["Energy", "1050 kJ (251 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test func aFigureIsReadUnderItsOwnHeadingWhenTheOtherColumnIsLost() {
    let reading = LabelReading(
      table([[nil, "Per serve", "Per 100 g"], ["Energy", nil, "1750 kJ (418 Cal)"]]))
    #expect(reading.perServing == nil)
    #expect(reading.per100 == kilojoules(1750))
    #expect(reading.offered?.basis == .per100)
  }

  @Test func headingsOneAboveTheOtherLeaveTheColumnsUnknown() {
    let reading = LabelReading(
      lines(["Per serve", "Per 100 g", "Energy 1050 kJ (251 Cal) 1750 kJ (418 Cal)"]))
    #expect(reading.offered == nil)
  }

  @Test func readsHeadingsSplitOverTwoRows() {
    let reading = LabelReading(
      table([["Serving size 60 g"], [nil, "Per serve"], [nil, nil, "Per 100 g"], cells]))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test func aHeadingGivenTwiceIsNoAnswer() {
    let reading = LabelReading(
      table([[nil, "Per serve", "Per 100 g"], [nil, "Per serve"], cells]))
    #expect(reading.offered == nil)
  }

  @Test func aHeadingGivenTwiceSideBySideIsNoAnswer() {
    let reading = LabelReading(
      table([[nil, "Per serve", "Per serve"], ["Energy", "1050 kJ (251 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test func twoFiguresUnderOneHeadingAreNoAnswer() {
    let reading = LabelReading(
      table([[nil, "Per serve"], ["Energy", "1050 kJ"], [nil, "1400 kJ"]]))
    #expect(reading.offered == nil)
  }

  @Test func aFigureAcrossTwoHeadingsIsNoAnswer() {
    let wide = LabelPiece("1400 kJ", left: 0.4, top: 0.1, width: 0.4, height: 0.03)
    let reading = LabelReading(table([[nil, "Per serve", "Per 100 g"], ["Energy"]]) + [wide])
    #expect(reading.offered == nil)
  }

  @Test func aFigureSharingAPieceWithItsNameIsPlacedByWhereItSitsInTheText() {
    let joined = LabelPiece(
      "Energy              1750 kJ", left: 0.05, top: 0.05, width: 0.75, height: 0.03)
    let reading = LabelReading(table([[nil, "Per serve", "Per 100 g"]]) + [joined])
    #expect(reading.perServing == nil)
    #expect(reading.per100 == kilojoules(1750))
  }

  @Test func readsAWholeRowUnderSeparateHeadings() {
    let reading = LabelReading(
      table([[nil, "Per serve", "Per 100 g"], ["Energy 1050 kJ 1750 kJ"]]))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
  }

  @Test func twoColumnsAreConfirmedOnlyByEachOther() {
    let reading = LabelReading(table([[nil, "Per serve", "Per 100 g"], cells]))
    #expect(reading.offered?.needsChecking == true)
  }

  @Test(arguments: ["1.050 kJ", "1.0500 kJ", "1.050,5 kJ"])
  func aFullStopIsNeverReadAsThousands(figure: String) {
    let reading = LabelReading(
      table([
        ["Serving size 50 g"], [nil, "Per serve", "Per 100 g"], ["Energy", figure, "2.100 kJ"],
      ]))
    #expect(reading.offered == nil)
  }

  @Test(arguments: [
    "Energy kJ 850 Cal 203", "Energy kJ 850 kJ 1400", "Energy (kJ/kcal) 850 203",
    "Energy (kJ/kcal) 850",
    "Energy (kJ) 1 050", "Energy (kJ) 6.0 g",
  ])
  func withholdsWhereTheUnitsAreUnclear(row: String) {
    #expect(LabelReading(lines(["Per serve", row])).offered == nil)
  }

  @Test(arguments: [("Energy (kJ)", "850"), ("Energy kJ", "850"), ("Energy (Cal)", "203")])
  func takesTheUnitFromTheName(name: String, figure: String) {
    let reading = LabelReading(table([[nil, "Per serve"], [name, figure]]))
    #expect(reading.offered?.energy.kilojoules == 850 || figure == "203")
    #expect(reading.offered != nil)
  }

  @Test func takesTheUnitFromTheNameForEachColumn() {
    let reading = LabelReading(
      table([
        ["Serving size 60 g"], [nil, "Per serve", nil, "Per 100 g"],
        ["Energy (kJ)", "1050", "12%", "1750"],
      ]))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test func readsAUKPanel() {
    let reading = LabelReading(
      table([
        ["NUTRITION"], ["Typical values", "per 100g", "per serving (30g)"],
        ["Energy", "1550kJ", "465kJ"], [nil, "370kcal", "111kcal"], ["Fat", "6.0g", "1.8g"],
      ]))
    #expect(reading.per100 == kilojoules(1550))
    #expect(reading.perServing == kilojoules(465))
    #expect(reading.offered?.energy == kilojoules(465))
    // With no serving size printed as such, the columns cannot vouch for each other.
    #expect(reading.offered?.needsChecking == true)
  }

  @Test func readsAHeadingRowThatArrivesWholeWithTypicalValues() {
    let reading = LabelReading(
      lines(["Typical values per 100g per serving", "Energy 1550 kJ 465 kJ"]))
    #expect(reading.per100 == kilojoules(1550))
    #expect(reading.perServing == kilojoules(465))
  }

  @Test(arguments: ["5 g protein per serve", "Typical protein per serve"])
  func aPieceWithOtherWordsIsNoHeadingWhateverIsBesideIt(note: String) {
    let reading = LabelReading(table([[nil, note], ["Energy", "1050 kJ (251 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test(arguments: ["Energy kJ: 1050 Cal: 251", "Energy kJ - 1050 Cal - 251"])
  func aMarkDoesNotHideTheUnitBeforeAFigure(row: String) {
    #expect(LabelReading(lines(["Per serve", row])).offered == nil)
  }

  @Test func aRowLongerThanAnyPanelsIsNotRead() {
    func reading(marks: Int) -> LabelReading {
      // Dot leaders in a cell of their own, to keep each piece within its limit.
      let leaders = String(repeating: ".", count: marks)
      // "Energy", "1050" and "kJ" make three more tokens.
      return LabelReading(table([[nil, "Per serve"], ["Energy \(leaders)", "1050 kJ"]]))
    }
    #expect(reading(marks: Rules.mostRowTokens - 3).perServing == kilojoules(1050))
    #expect(reading(marks: Rules.mostRowTokens - 2).offered == nil)
  }

  @Test func aClaimCellIsNotAHeading() {
    let reading = LabelReading(
      table([["Protein", "5 g per serve"], ["Energy", "1750 kJ (418 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test func wordsEitherSideOfAnotherCellAreNotJoined() {
    let reading = LabelReading(table([["Per", "biscuit", "100 g"], ["Energy 350 kJ (84 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test func aLoneColumnFromWholeLinesIsToBeChecked() {
    // The per 100 g heading and the figure per serve are both lost.
    let reading = LabelReading(lines(["Per serve", "Energy 1750 kJ (418 Cal)"]))
    #expect(reading.offered?.needsChecking == true)
  }

  @Test(arguments: ["Per 30 g serving", "Per 30g serve"])
  func aHeadingMayGiveTheWeightOfAServe(heading: String) {
    let reading = LabelReading(
      table([[nil, heading, "per 100g"], ["Energy", "465 kJ", "1550 kJ"]]))
    #expect(reading.perServing == kilojoules(465))
    #expect(reading.per100 == kilojoules(1550))
    #expect(reading.servingSize == LabelAmount(tenths: 300, unit: .grams))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test func readsThatHeadingInAWholeRow() {
    let reading = LabelReading(
      lines(["Typical values Per 100g Per 30g serve", "Energy 1550 kJ 465 kJ"]))
    #expect(reading.perServing == kilojoules(465))
    #expect(reading.per100 == kilojoules(1550))
  }

  @Test func aPrintedServingSizeOutranksTheHeadings() {
    let reading = LabelReading(
      table([["Serving size 40 g"], [nil, "Per 30 g serving"], ["Energy", "465 kJ"]]))
    #expect(reading.servingSize == LabelAmount(tenths: 400, unit: .grams))
  }

  @Test(arguments: ["Energy kJ: 300 Cal: 72 avg", "Energy kJ 300 Cal 72 approx"])
  func aWordAfterTheLastFigureDoesNotMoveTheUnits(row: String) {
    #expect(LabelReading(lines(["Per serve", row])).offered == nil)
  }

  @Test(arguments: ["5 g", "5g", "500 mL"])
  func anAmountInTheCellBeforeAHeadingMakesItAClaim(amount: String) {
    let reading = LabelReading(
      table([["Protein", amount, "per serve"], ["Energy", nil, "1750 kJ (418 Cal)"]]))
    #expect(reading.offered == nil)
  }

  @Test func theAmountOfTheHeadingBeforeIsNoClaim() {
    let reading = LabelReading(lines(["Per 100 g Per serving", "Energy 1550 kJ 465 kJ"]))
    #expect(reading.perServing == kilojoules(465))
    #expect(reading.per100 == kilojoules(1550))
  }

  @Test(arguments: [
    ["Calories 418 Cal 1750 kJ"], ["Calories 1750 kJ (418 Cal)"],
    ["CALORIES: 418 Cal / 1750 kJ"], ["Energy", "(Calories) 418 Cal 1750 kJ"],
  ])
  func aLineNamedCaloriesIsNotACellOfFigures(rows: [String]) {
    // The per 100 g heading and the figure per serve are both lost.
    let reading = LabelReading(lines(["Per serve"] + rows))
    #expect(reading.offered?.needsChecking != false)
  }

  @Test(arguments: [["90 mg"], ["5 g*"], ["5 g", "*"], ["(5 g)"]])
  func anAmountOfAnythingBeforeAHeadingMakesItAClaim(cells: [String]) {
    let reading = LabelReading(
      table([["Sodium"] + cells + ["per serve"], ["Energy", nil, "1750 kJ (418 Cal)"]]))
    #expect(reading.offered == nil)
  }

  /// Rows of headings above a figure per serve and one per 100 g, and whether the number per
  /// serve then has to be checked.
  @Test(arguments: [
    HeadingRow("Serving size 60 g", [nil, "Per serve 60 g", "Per 100 g"]),
    HeadingRow(
      "Serving size 60 g", [nil, "Per serve 60 g", "Per 100 g"],
      [nil, "1050 kJ (251 Cal)", "1750 kJ (418 Cal)"]),
    HeadingRow(nil, [nil, "Per serve 60g", "Per 100g"], check: true),
    HeadingRow(
      "Serving size 250 mL", [nil, "Per serving 250 mL", "Per 100 mL"],
      [nil, "450 kJ", "180 kJ"], serve: 450, hundred: 180),
    HeadingRow(
      "Serving size 60 g", [nil, "Per serve", "60 g", "Per 100 g"],
      [nil, "1050 kJ", nil, "1750 kJ"]),
    HeadingRow("Serving size 60 g", [nil, "Per serve 60 g Per 100 g"]),
    HeadingRow(nil, ["Serving size: 60 g", "Per serve", "Per 100 g"], check: true),
    HeadingRow(
      nil, ["Serving size:", "60 g", "Per serve"], [nil, nil, "1050 kJ (251 Cal)"],
      hundred: nil),
    HeadingRow(
      nil, ["Serve size 2 biscuits (60g)", "Per serve", "Per 100 g"], check: true),
    HeadingRow("Serving size 60 g", [nil, "Per serve (60 g)", "Per 100 g"]),
    HeadingRow("Serving size 60 g", [nil, "Per 60 g serve", "Per 100 g"]),
    HeadingRow(
      "Serving size 60 g", [nil, "Quantity per serving 60 g", "Quantity per 100 g"]),
    HeadingRow(
      "Serving size 60 g", [nil, "Per 100 g", "Per serve 60 g"], [nil, "1750 kJ", "1050 kJ"]),
  ])
  func aServeWeightByAHeadingIsNoClaim(row: HeadingRow) {
    let size = row.size.map { [[$0] as [String?]] } ?? []
    let reading = LabelReading(table(size + [row.headings, ["Energy"] + row.energy.dropFirst()]))
    #expect(reading.perServing == kilojoules(row.serve))
    #expect(reading.per100 == row.hundred.map(kilojoules))
    #expect(reading.offered?.energy == kilojoules(row.serve))
    #expect(reading.offered?.needsChecking == row.check)
  }

  @Test func theAmountOfAnEarlierPerIsNoClaim() {
    let reading = LabelReading(
      table([[nil, "Per 30 g", "Per 100 g"], ["Energy", nil, "1750 kJ (418 Cal)"]]))
    #expect(reading.per100 == kilojoules(1750))
  }
}

struct HeadingRow: Sendable {
  let size: String?
  let headings: [String?]
  let energy: [String?]
  let serve: Int
  let hundred: Int?
  let check: Bool

  init(
    _ size: String?, _ headings: [String?], _ energy: [String?] = [nil, "1050 kJ", "1750 kJ"],
    serve: Int = 1050, hundred: Int? = 1750, check: Bool = false
  ) {
    self.size = size
    self.headings = headings
    self.energy = energy
    self.serve = serve
    self.hundred = hundred
    self.check = check
  }
}
