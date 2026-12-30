import Testing
import Tracking

/// A picture's text laid out as a table: each cell its own piece, `nil` cells left out.
func table(_ rows: [[String?]]) -> [LabelPiece] {
  rows.enumerated().flatMap { row, cells in
    cells.enumerated().compactMap { column, text in
      text.map {
        LabelPiece(
          $0, left: 0.05 + 0.3 * Double(column), top: 0.05 * Double(row), width: 0.2, height: 0.03)
      }
    }
  }
}

func lines(_ texts: [String]) -> [LabelPiece] {
  table(texts.map { [$0] })
}

func kilojoules(_ figure: Int) -> Energy { Energy(kilojoules: figure)! }

private let sample: [[String?]] = [
  ["NUTRITION INFORMATION"], ["Serving size: 60 g (sample label)"],
  [nil, "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
  ["Protein", "6.0 g", "10.0 g"], ["Sodium", "90 mg", "150 mg"],
]

struct LabelParserTests {
  @Test func readsTheSampleLabel() {
    let reading = LabelReading(table(sample))
    #expect(reading.servingSize == LabelAmount(tenths: 600, unit: .grams))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
    #expect(
      reading.offered
        == LabelReading.Offered(energy: kilojoules(1050), basis: .serving, needsChecking: false))
  }

  @Test func readsRowsThatArriveWhole() {
    let reading = LabelReading(
      lines(sample.map { $0.compactMap(\.self).joined(separator: " ") }))
    #expect(reading == LabelReading(table(sample)))
  }

  @Test func takesPiecesInAnyOrderAndALittleOutOfLevel() {
    let tilted = table(sample).map { piece in
      LabelPiece(
        piece.text, left: piece.left, top: piece.top + piece.left * 0.01, width: piece.width,
        height: piece.height)
    }
    #expect(LabelReading(tilted.reversed()) == LabelReading(table(sample)))
  }

  @Test func readsColumnsInEitherOrder() {
    let reading = LabelReading(
      table([
        ["Serving size: 250mL"], [nil, "Per 100 mL", "Per serving"],
        ["ENERGY", "180kJ", "450kJ"],
      ]))
    #expect(reading.perServing == kilojoules(450))
    #expect(reading.per100 == kilojoules(180))
    #expect(reading.servingSize == LabelAmount(tenths: 2500, unit: .millilitres))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test(arguments: [
    "1050 kJ", "1,050kJ", "1050KJ", "1O50 kJ", "l050 kJ", "1050.4 kJ", "1049.5kj",
    "1050 kJ (251 Cal)", "1050kJ/251Cal", "1,050 kJ 251 kcal",
  ])
  func readsAFigureHoweverItIsPrinted(figure: String) {
    let reading = LabelReading(lines(["Per serve", "Energy \(figure)"]))
    #expect(reading.perServing == kilojoules(1050))
  }

  @Test func turnsCaloriesIntoKilojoules() {
    let reading = LabelReading(lines(["Per serve", "Calories 251 Cal"]))
    #expect(reading.perServing == Energy(calories: 251))
  }

  @Test func readsCaloriesPrintedOnTheNextRow() {
    let reading = LabelReading(
      table([
        ["Serving size: 60 g"], [nil, "Avg Quantity", "Avg Quantity"],
        [nil, "Per Serving", "Per 100g"], ["Energy", "1050kJ", "1750kJ"],
        [nil, "(251 Cal)", "(418 Cal)"], ["Protein", "6 g", "10 g"],
      ]))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test func leavesOutPercentagesAndTheDailyIntakeNote() {
    let reading = LabelReading(
      table([
        ["Serving size: 60 g"], [nil, "Per serve", "%DI* per serve", "Per 100 g"],
        ["Energy", "1050 kJ", "12%", "1750 kJ"],
        ["*%DI based on an average adult diet of 8700 kJ."],
        ["Energy intake of 8700 kJ is an average."],
      ]))
    #expect(reading.perServing == kilojoules(1050))
    #expect(reading.per100 == kilojoules(1750))
    #expect(reading.offered?.needsChecking == false)
  }

  /// Each breaks one check, or leaves the number with nothing to confirm it.
  @Test(arguments: [
    // Per serve is not 60% of per 100 g.
    ["Serving size 60 g", "Per serve Per 100 g", "Energy 1650 kJ 1750 kJ"],
    // More than pure fat.
    ["Serving size 50 g", "Per serve Per 100 g", "Energy 1900 kJ 3800 kJ"],
    ["Serving size 50 g", "Per serve Per 100 g", "Energy 0 kJ 0 kJ"],
    // kJ and Cal disagree, though the columns agree.
    ["Serving size 60 g", "Per serve Per 100 g", "Energy 1050 kJ 1750 kJ", "300 Cal 418 Cal"],
    // The other column's Cal disagree.
    ["Per serve Per 100 g", "Energy 1050 kJ (251 Cal) 1750 kJ (300 Cal)"],
    // Nothing to compare with.
    ["Per serve", "Energy 1050 kJ"],
    ["Serving size 60 g", "Per 100 g", "Energy 1750 kJ"],
    ["Per serve Per 100 g", "Energy 1050 kJ 1750 kJ"],
    // Grams cannot be weighed against millilitres.
    ["Serving size 60 mL", "Per serve Per 100 g", "Energy 1050 kJ 1750 kJ"],
    // A Cal figure is missing from one column.
    ["Serving size 60 g", "Per serve Per 100 g", "Energy 1050 kJ 251 Cal 1750 kJ"],
  ])
  func asksForANumberToBeChecked(text: [String]) {
    #expect(LabelReading(lines(text)).offered?.needsChecking == true)
  }

  @Test(arguments: [("Per 100 g", "1750 kJ (418 Cal)"), ("Per serve", "1050 kJ (251 Cal)")])
  func kilojoulesAndCaloriesConfirmEachOther(heading: String, figure: String) {
    let reading = LabelReading(table([[nil, heading], ["Energy", figure]]))
    #expect(reading.offered?.needsChecking == false)
  }

  @Test(arguments: [
    (1155, 1750, false), (1156, 1750, true), (945, 1750, false), (944, 1750, true),
    (2220, 3700, false), (2221, 3701, true),
  ])
  func allowsUpToItsLimits(serve: Int, hundred: Int, needsChecking: Bool) {
    let text = ["Serving size 60 g", "Per serve Per 100 g", "Energy \(serve) kJ \(hundred) kJ"]
    #expect(LabelReading(lines(text)).offered?.needsChecking == needsChecking)
  }

  @Test(arguments: [(251, false), (252, true), (227, false), (226, true)])
  func allowsCaloriesWithinFivePercent(calories: Int, needsChecking: Bool) {
    let reading = LabelReading(
      table([[nil, "Per serve"], ["Energy", "1000 kJ \(calories) Cal"]]))
    #expect(reading.offered?.needsChecking == needsChecking)
  }

  @Test func offersPer100WhenThatIsAllThereIs() {
    let reading = LabelReading(lines(["Per 100 g", "Energy 1750 kJ"]))
    #expect(reading.perServing == nil)
    #expect(reading.offered?.basis == .per100)
    #expect(reading.offered?.energy == kilojoules(1750))
  }

  /// Which column a figure is in, or what it says, would be a guess.
  @Test(arguments: [
    [], ["Energy 1050 kJ"], ["Energy 1050 kJ 1750 kJ"],
    ["Per serve Per 100 g", "Energy 1750 kJ"],
    ["Per serve", "Energy 1050 kJ 1750 kJ"], ["Per serve", "Energy 1 050 kJ"],
    ["Per serve", "Energy 10,50 kJ"], ["Per serve", "Energy -50 kJ"],
    ["Per serve", "Energy 999999999999999999999 kJ"], ["Per serve", "Energy 90000 Cal"],
    ["Per serve", "Protein 1050 kJ"], ["Per serve", "Energy 1050"],
  ])
  func offersNothingItWouldHaveToGuess(text: [String]) {
    #expect(LabelReading(lines(text)).offered == nil)
  }

  @Test func aNoteBelowThePanelIsNotAHeading() {
    let reading = LabelReading(lines(["Energy 1050 kJ", "Fibre", "4 g per serve"]))
    #expect(reading.offered == nil)
  }

  @Test(arguments: [
    ("Serving size: 37.5 g", 375), ("Serve size 2 biscuits (30g)", 300),
    ("SERVING SIZE: 6O g", 600),
  ])
  func readsTheServingSize(text: String, tenths: Int) {
    #expect(LabelReading(lines([text])).servingSize?.tenths == tenths)
  }

  @Test(arguments: [
    "Servings per package: 4", "Serving size: 1 slice", "Serving size: 0 g",
    "Serving size: 30 g or 45 g", "Serving size: 20000 g",
  ])
  func findsNoServingSizeWhereThereIsNone(text: String) {
    #expect(LabelReading(lines([text])).servingSize == nil)
  }

  @Test func readsNoMoreThanItsLimits() {
    let long = String(repeating: " ", count: 500)
    #expect(LabelReading(lines(["Per serve", "Energy 1050 kJ" + long])).offered == nil)
    let many = Array(repeating: "x", count: 1000) + ["Per serve", "Energy 1050 kJ"]
    #expect(LabelReading(lines(many)).offered == nil)
  }

  @Test func takesAPictureWithNoSense() {
    let odd = LabelPiece("Energy 1050 kJ", left: .nan, top: .infinity, width: -1, height: .nan)
    #expect(LabelReading([odd, odd]).offered == nil)
  }
}
