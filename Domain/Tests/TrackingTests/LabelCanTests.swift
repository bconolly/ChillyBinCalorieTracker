import Foundation
import Testing
import Tracking

/// What the phone read from a photo of a drink can, held a little askew with dirt on the "100" of
/// its second heading. The words round the panel are made up.
private let can: [(String, Double, Double, Double, Double)] = [
  ("NUTRITION INFORMATION", 0.366, 0.311, 0.325, 0.038),
  ("LOW JOULE", 0.846, 0.297, 0.152, 0.032),
  ("INOREDIENTS:", 0.853, 0.327, 0.141, 0.024),
  ("SERVINGS PER PACKAGE: 1", 0.237, 0.340, 0.336, 0.040),
  ("(330, 331), NA", 0.862, 0.353, 0.136, 0.030),
  ("SERVING SIZE: 375 mL", 0.234, 0.369, 0.287, 0.037),
  ("AVG QTY", 0.474, 0.403, 0.115, 0.029),
  ("AVG OTY", 0.642, 0.393, 0.118, 0.032),
  ("(950, 952, 95", 0.868, 0.379, 0.130, 0.031),
  ("PER SERVING", 0.447, 0.426, 0.180, 0.033),
  ("PER 190 ML", 0.626, 0.421, 0.162, 0.032),
  ("EXTRACT (C", 0.870, 0.407, 0.127, 0.029),
  ("ENERGY", 0.236, 0.470, 0.106, 0.032),
  ("38 kJ", 0.491, 0.463, 0.083, 0.030),
  ("10 kJ", 0.670, 0.459, 0.080, 0.028),
  ("FL", 0.802, 0.440, 0.034, 0.043),
  ("MADE IN AI", 0.873, 0.436, 0.125, 0.028),
  ("2 BEVERAG", 0.872, 0.463, 0.127, 0.034),
  ("PROTEIN", 0.235, 0.500, 0.120, 0.033),
  ("0g", 0.511, 0.494, 0.052, 0.032),
  ("0g", 0.687, 0.489, 0.052, 0.032),
  ("7777, NOPE", 0.879, 0.496, 0.118, 0.030),
  ("FAT, TOTAL", 0.232, 0.529, 0.145, 0.035),
  ("0g", 0.514, 0.524, 0.052, 0.030),
  ("0g", 0.690, 0.519, 0.052, 0.030),
  ("On", 0.807, 0.528, 0.066, 0.028),
  ("THIRST CR", 0.880, 0.522, 0.119, 0.033),
  ("-SATURATED", 0.258, 0.557, 0.174, 0.030),
  ("0g", 0.517, 0.552, 0.052, 0.030),
  ("0 g", 0.690, 0.547, 0.052, 0.030),
  ("CARBOHYDRATE", 0.244, 0.583, 0.208, 0.032),
  ("0 g", 0.517, 0.580, 0.052, 0.030),
  ("CO", 0.810, 0.554, 0.063, 0.026),
  ("MARKS US", 0.881, 0.554, 0.117, 0.028),
  ("0g", 0.693, 0.575, 0.052, 0.030),
  ("- SUGARS", 0.264, 0.612, 0.133, 0.028),
  ("0g", 0.520, 0.608, 0.052, 0.030),
  ("0 g", 0.693, 0.606, 0.052, 0.028),
  ("nO", 0.805, 0.593, 0.071, 0.030),
  ("DIETARY FIBRE", 0.252, 0.637, 0.188, 0.029),
  ("0 g", 0.523, 0.633, 0.049, 0.028),
  ("0 g", 0.693, 0.631, 0.052, 0.028),
  ("7000 555 1", 0.879, 0.638, 0.118, 0.024),
  ("417", 0.000, 0.659, 0.144, 0.041),
  ("SODIUM", 0.255, 0.663, 0.109, 0.030),
  ("90 mg", 0.503, 0.659, 0.089, 0.026),
  ("24 mg", 0.672, 0.655, 0.089, 0.026),
  ("70000001 10c PADDINGS WORDINESS FILLER/SCRAPS IN abc", -0.002, 0.675, 0.998, 0.083),
  ("PARTICIPATING STATE TERRITORY OF PURCHASE", 0.370, 0.707, 0.563, 0.042),
]

/// The pieces as of a picture three quarters as wide as it is high, turned about its middle.
func turned(_ pieces: [LabelPiece], degrees: Double) -> [LabelPiece] {
  let (sine, cosine, aspect) = (sin(degrees * .pi / 180), cos(degrees * .pi / 180), 0.75)
  return pieces.map { piece in
    let across = (piece.left + piece.width / 2 - 0.5) * aspect
    let down = piece.top + piece.height / 2 - 0.5
    let (wide, high) = (piece.width * aspect, piece.height)
    let width = (wide * cosine + high * abs(sine)) / aspect
    let height = wide * abs(sine) + high * cosine
    return LabelPiece(
      piece.text, left: (across * cosine - down * sine) / aspect + 0.5 - width / 2,
      top: across * sine + down * cosine + 0.5 - height / 2, width: width, height: height)
  }
}

/// Whether `tilted` read the same figures as `level`, and is no surer of its offer.
func readsAs(_ tilted: LabelReading, _ level: LabelReading) -> Bool {
  tilted.servingSize == level.servingSize && tilted.perServing == level.perServing
    && tilted.per100 == level.per100 && tilted.per100Unit == level.per100Unit
    && tilted.offered?.energy == level.offered?.energy
    && tilted.offered?.basis == level.offered?.basis
    && (tilted.offered?.needsChecking != false || level.offered?.needsChecking == false)
}

private func canPieces(heading: String = "PER 190 ML") -> [LabelPiece] {
  can.map {
    LabelPiece(
      $0.0 == "PER 190 ML" ? heading : $0.0, left: $0.1, top: $0.2, width: $0.3, height: $0.4)
  }
}

/// A level panel with room between its columns.
private func panel(_ headings: [String?] = ["PER SERVING", "PER 100 mL"]) -> [LabelPiece] {
  table([["SERVING SIZE: 375 mL"], [nil] + headings, ["ENERGY", "38 kJ", "10 kJ"]])
}

private func offered(needsChecking: Bool) -> LabelReading.Offered {
  LabelReading.Offered(energy: kilojoules(38), basis: .serving, needsChecking: needsChecking)
}

struct LabelCanTests {
  @Test(arguments: [0.0, 3, -3])
  func readsTheCanLabel(degrees: Double) {
    let reading = LabelReading(turned(canPieces(), degrees: degrees))
    #expect(reading.servingSize == LabelAmount(tenths: 3750, unit: .millilitres))
    #expect(reading.offered == offered(needsChecking: true))
    #expect(reading.per100 == nil)
  }

  /// The can was photographed about 3 degrees askew, so turned by as much it lies level.
  @Test(arguments: [0.0, 3, -3])
  func confirmsTheCanWithItsDirtGoneOnlyWhereItLiesLevel(degrees: Double) {
    let reading = LabelReading(turned(canPieces(heading: "PER 100 mL"), degrees: degrees))
    #expect(reading.servingSize == LabelAmount(tenths: 3750, unit: .millilitres))
    #expect(reading.per100 == kilojoules(10))
    #expect(reading.offered == offered(needsChecking: degrees != 3))
  }

  @Test(arguments: ["PER 190 ML", "Per 30 g", "PER 1OO0 mL"])
  func aHeadingNotUnderstoodKeepsItsColumnAndAsksForACheck(heading: String) {
    let reading = LabelReading(panel(["PER SERVING", heading]))
    #expect(reading.offered == offered(needsChecking: true))
    #expect(reading.per100 == nil && reading.per100Unit == nil)
  }

  @Test func offersNothingUnderOnlyAHeadingNotUnderstood() {
    #expect(LabelReading(panel([nil, "PER 190 ML"])).offered == nil)
    #expect(LabelReading(panel(["PER 190 ML", nil])).offered == nil)
  }

  @Test func readsHeadingsThatArriveAsOnePiece() {
    let pieces =
      panel([nil, nil]) + [
        LabelPiece("PER SERVING PER 190mL", left: 0.35, top: 0.05, width: 0.5, height: 0.03)
      ]
    #expect(LabelReading(pieces).offered == offered(needsChecking: true))
  }

  /// The second heading starts a little before the first ends.
  private func touching(by overlap: Double) -> LabelReading {
    LabelReading(
      panel([nil, nil]) + [
        LabelPiece("PER SERVING", left: 0.35, top: 0.05, width: 0.3, height: 0.03),
        LabelPiece("PER 100 mL", left: 0.65 - overlap, top: 0.05, width: 0.2, height: 0.03),
      ])
  }

  @Test func readsHeadingsThatBarelyTouch() {
    #expect(touching(by: 0.002).offered == offered(needsChecking: false))
    #expect(touching(by: 0.1).offered == nil)
  }

  @Test func takesAWeightInBracketsAsNoColumn() {
    let pieces = panel(["PER SERVING (per 375 mL)", "PER 100 mL"])
    #expect(LabelReading(pieces).offered == offered(needsChecking: false))
  }

  @Test func leavesOutPrintBesideThePanel() {
    let print = LabelPiece("2 BEVERAG", left: 0.92, top: 0.1, width: 0.08, height: 0.03)
    #expect(readsAs(LabelReading(panel() + [print]), LabelReading(panel())))
  }

  @Test func printBesideThePanelButBelowItChangesNothing() {
    let print = LabelPiece("2 BEVERAG", left: 0.92, top: 0.3, width: 0.08, height: 0.03)
    #expect(LabelReading(panel() + [print]) == LabelReading(panel()))
  }

  @Test(arguments: ["1750 kJ", "2", "1750 kJoules"])
  func aFigureBesideThePanelStillCounts(figure: String) {
    let beside = LabelPiece(figure, left: 0.9, top: 0.1, width: 0.09, height: 0.03)
    #expect(LabelReading(panel() + [beside]).offered?.needsChecking != false)
  }

  /// A piece by the middle of it.
  private func at(_ text: String, _ across: Double, _ down: Double, _ width: Double) -> LabelPiece {
    LabelPiece(text, left: across - width / 2, top: down - 0.015, width: width, height: 0.03)
  }

  /// A level panel with bare figures under its "Energy (kJ)", and print that slants elsewhere.
  private func besideSlantedPrint(
    from top: Double, energyRead: Bool = true,
    row: [String] = ["Sodium (mg)", "120", "200"],
    words: [String] = [
      "Crisp", "Sunny", "Meadow", "Bright", "Harvest", "Golden", "Fresh", "Valley",
    ]
  ) -> [LabelPiece] {
    var pieces = [
      at("Serving size 60 g", 0.15, 0.01, 0.2),
      at("Per serve", 0.50, 0.10, 0.07), at("Per 100 g", 0.58, 0.10, 0.07),
      at(row[0], 0.125, 0.20, 0.15), at(row[1], 0.50, 0.20, 0.07),
      at(row[2], 0.58, 0.20, 0.07), at("Energy (kJ)", 0.125, 0.15, 0.15),
    ]
    if energyRead {
      pieces += [at("1050", 0.50, 0.15, 0.07), at("1750", 0.58, 0.15, 0.07)]
    }
    return pieces
      + words.enumerated().map { index, word in
        let across = 0.05 + 0.1 * Double(index)
        return at(word, across, top + 0.12 * across, 0.05)
      }
  }

  /// The print far from the panel, and near enough to it to be taken for its tilt.
  @Test(arguments: [0.5, 0.22])
  func readsALevelPanelBesideSlantedPrint(top: Double) {
    let offer = LabelReading(besideSlantedPrint(from: top)).offered
    #expect(offer?.energy == kilojoules(1050) && offer?.basis == .serving)
    // Near, levelling reads other figures, so even the right one is checked.
    #expect(offer?.needsChecking == (top < 0.5))
  }

  @Test(arguments: [["Sodium (mg)", "120", "200"], ["From fat", "120 kJ", "200 kJ"]])
  func neverTrustsFiguresThatOnlyALevellingFinds(row: [String]) {
    let pieces = besideSlantedPrint(from: 0.22, energyRead: false, row: row)
    #expect(LabelReading(pieces).offered?.needsChecking != false)
  }

  @Test func prefersTheFigureAsPlacedToBareOnesThatOnlyALevellingFinds() {
    // Without its other column, the figure as placed is not proven.
    let pieces = besideSlantedPrint(from: 0.22).filter { $0.text != "1750" }
    #expect(LabelReading(pieces).offered?.energy == kilojoules(1050))
  }

  @Test func checksOneFigureReadForTwoDifferentColumns() {
    // Levelled, it is read per 100 g. The slanted words are too short to be left out.
    let pieces = besideSlantedPrint(
      from: 0.22, row: ["From fat", "*", "1050 kJ (251 Cal)"],
      words: ["Oat", "Soy", "Rye", "Fig", "Pea", "Nut", "Yam", "Egg"])
    #expect(
      LabelReading(pieces).offered
        == LabelReading.Offered(energy: kilojoules(1050), basis: .serving, needsChecking: true))
  }

  /// Levelled, the figure of the other column is offered, close enough to pass for the same one.
  @Test func confirmsNoFigureButTheOneAsPlaced() {
    let table: [(String, Double, Double)] = [
      ("Serving size: 95.4 g", 0.016, -0.009), ("Per 100 g", 0.414, 0.048),
      ("Per serve", 0.614, 0.052), ("Energy", 0.013, 0.091), ("2,347 kJ", 0.412, 0.098),
      ("2,266 kJ", 0.612, 0.102), ("Protein", 0.009, 0.191), ("6.0 g", 0.409, 0.198),
      ("10.0 g", 0.609, 0.202), ("2347 kJ (561 Cal)", 0.753, 0.204), ("per 100 g", 0.752, 0.239),
    ]
    var pieces = table.map {
      LabelPiece(
        $0.0, left: $0.1, top: $0.2, width: $0.0 == "per 100 g" ? 0.101 : 0.181, height: 0.033)
    }
    pieces += [0, 1, 2, 3, 4, 5, 7].map { (index: Int) in
      LabelPiece(
        "Meadow", left: 0.01 + 0.0894 * Double(index), top: 0.178 + 0.0145 * Double(index),
        width: 0.061, height: 0.031)
    }
    let offer = LabelReading(pieces).offered
    #expect(offer?.needsChecking != false || offer?.energy == kilojoules(2266))
  }

  /// The stray words in the energy's row keep it from being read as placed. Dropped as print
  /// beside the panel, they would let a claim's "per serve" head the column per 100 g.
  @Test func confirmsNothingThatOnlyDroppingPrintFinds() {
    let table: [(String, Double, Double, Double, Double)] = [
      ("NUTRITION INFORMATION", 0.116, -0.100, 0.330, 0.030),
      ("Servings per package: 4", 0.116, -0.060, 0.250, 0.028),
      ("1313 kJ (314 Cal)", 0.443, -0.016, 0.180, 0.030),
      ("per serve", 0.443, 0.019, 0.100, 0.028), ("Serving size: 93 g", 0.116, 0.080, 0.220, 0.028),
      ("Energy", 0.116, 0.177, 0.100, 0.024), ("1412 kJ (337 Cal)", 0.392, 0.177, 0.175, 0.025),
      ("Crisp", 0.044, 0.182, 0.060, 0.030), ("Meadow", 0.224, 0.170, 0.060, 0.030),
      ("Golden", 0.314, 0.165, 0.060, 0.030), ("Protein", 0.116, 0.220, 0.100, 0.026),
      ("6.0 g", 0.392, 0.220, 0.060, 0.026), ("Fat, total", 0.116, 0.256, 0.120, 0.026),
      ("3 g", 0.392, 0.256, 0.040, 0.026),
    ]
    let pieces = table.map {
      LabelPiece($0.0, left: $0.1, top: $0.2, width: $0.3, height: $0.4)
    }
    #expect(LabelReading(pieces).offered?.needsChecking != false)
  }

  @Test func aSlightTiltKeepsWhatThePiecesAsPlacedConfirm() {
    let pieces = [
      at("Serving size 60 g", 0.15, 0.05, 0.2), at("Per serve", 0.5, 0.1, 0.07),
      at("Per 100 g", 0.7, 0.1, 0.07), at("Energy (kJ)", 0.125, 0.15, 0.15),
      at("1050", 0.5, 0.15, 0.07), at("1750", 0.7, 0.15, 0.07),
    ]
    let offer = LabelReading(turned(pieces, degrees: 1.5)).offered
    #expect(offer?.energy == kilojoules(1050) && offer?.needsChecking == false)
  }

  /// A column per 100 g and one per serve, with a claim in kJ below, and print that slants up to it.
  @Test func neverConfirmsTheClaimThatOnlyALevellingPutsInAColumn() {
    let table: [(String, Double, Double, Double, Double)] = [
      ("NUTRITION INFORMATION", 0.095, 0.234, 0.330, 0.036),
      ("Serving size: 30 g", 0.095, 0.324, 0.250, 0.037),
      ("Per 100 g", 0.380, 0.366, 0.103, 0.035), ("Per serve", 0.557, 0.368, 0.103, 0.037),
      ("Energy (kJ)", 0.095, 0.410, 0.100, 0.036), ("2119", 0.380, 0.411, 0.046, 0.035),
      ("636", 0.557, 0.411, 0.035, 0.037), ("19", 0.380, 0.455, 0.050, 0.036),
      ("47", 0.380, 0.499, 0.050, 0.035), ("48", 0.557, 0.499, 0.050, 0.037),
      ("2119 kJ (506 Cal)", 0.634, 0.574, 0.180, 0.030), ("per 100 g", 0.634, 0.609, 0.100, 0.028),
    ]
    var pieces = table.map {
      LabelPiece($0.0, left: $0.1, top: $0.2, width: $0.3, height: $0.4)
    }
    let words = ["Crisp", "Sunny", "Meadow", "Bright", "Harvest", "Golden", "Fresh", "Valley"]
    pieces += words.enumerated().map { index, word in
      let (column, down) = index < 6 ? (index, 0.599) : (index - 6, 0.649)
      return LabelPiece(
        word, left: 0.227 + 0.09 * Double(column), top: down + 0.0108 * Double(column),
        width: 0.06, height: 0.03)
    }
    #expect(LabelReading(pieces).offered?.needsChecking != false)
  }

  @Test func printFarFromTheEnergyTiltsNothing() {
    #expect(LabelReading(besideSlantedPrint(from: 0.5, energyRead: false)).offered == nil)
  }

  /// The figures' boxes sit a fifth of the text's height low, and each a little off besides.
  @Test func readsALevelLabelWithUnevenBoxes() {
    let rows: [(Double, [(String, Double)])] = [
      (0, [("Serving size: 60 g", 0)]),
      (0, [("Per serve", 0.0542), ("Per 100 g", 0.0487)]),
      (0.1019, [("Energy", 0.1019), ("1050 kJ", 0.1024), ("1750 kJ", 0.1024)]),
      (0.1455, [("Protein", 0.1455), ("6.0 g", 0.1532), ("10.0 g", 0.1592)]),
      (0.1991, [("Fat", 0.1991), ("3 g", 0.2040), ("5 g", 0.2099)]),
      (0.2539, [("Sodium", 0.2539), ("120 mg", 0.2579), ("200 mg", 0.2526)]),
    ]
    let pieces = rows.flatMap { _, cells in
      cells.enumerated().map { index, cell in
        let column = cells.count == 2 ? index + 1 : index
        return LabelPiece(
          cell.0, left: [0.05, 0.3, 0.5][column], top: cell.1, width: cells.count == 1 ? 0.3 : 0.14,
          height: 0.03)
      }
    }
    #expect(
      LabelReading(pieces).offered
        == LabelReading.Offered(energy: kilojoules(1050), basis: .serving, needsChecking: false))
  }

  @Test(arguments: [["Protein 5 g"], ["Caffeine 5 g"], ["Caffeine 5", "g"]])
  func aClaimsAmountIsNotPrintBesideThePanel(claim: [String]) {
    let unit = claim.dropFirst().map { at($0, 0.2, 0.10, 0.02) }
    let pieces =
      unit + [
        at(claim[0], 0.08, 0.10, 0.12), at("per serve", 0.67, 0.10, 0.1),
        at("Per 100 g", 0.87, 0.10, 0.1), at("Energy", 0.45, 0.15, 0.1),
        at("1750 kJ (418 Cal)", 0.675, 0.15, 0.15),
      ]
    #expect(LabelReading(pieces).offered?.needsChecking != false)
  }

  @Test(arguments: ["Protein", "Dietary Fibre", "Sugars"])
  func asksForACheckWhereAHeadingSharesItsRowWithANutrient(nutrient: String) {
    // As in the claim "Protein 5 g per serve" with its amount lost.
    let pieces = [
      at(nutrient, 0.08, 0.10, 0.12), at("per serve", 0.67, 0.10, 0.1),
      at("Energy", 0.45, 0.15, 0.1), at("1750 kJ (418 Cal)", 0.675, 0.15, 0.15),
    ]
    #expect(
      LabelReading(pieces).offered
        == LabelReading.Offered(energy: kilojoules(1750), basis: .serving, needsChecking: true))
  }

  @Test(arguments: ["High protein", "Low sugar"])
  func aNutrientAfterTheHeadingsAsksForNoCheck(boast: String) {
    let beside = LabelPiece(boast, left: 0.9, top: 0.05, width: 0.09, height: 0.03)
    #expect(LabelReading(panel() + [beside]).offered == offered(needsChecking: false))
  }

  @Test(arguments: ["1750 kJ", "2 FL"])
  func printBesideTheEnergyStillCounts(text: String) {
    // The figure on the row under the energy, and the scrap on its own row.
    let top = text == "1750 kJ" ? 0.15 : 0.1
    let beside = LabelPiece(text, left: 0.92, top: top, width: 0.08, height: 0.03)
    #expect(LabelReading(panel() + [beside]).offered?.needsChecking != false)
  }

  /// Turned, the box round a wide piece reaches into the rows beside its own.
  @Test func keepsTheRowsOfWidePiecesApartWhenTilted() {
    let row = { (texts: [String], down: Double) in
      zip(texts, [0.07, 0.45, 0.85]).map { at($0, $1, down, 0.34) }
    }
    let pieces =
      row(["Serving size: 60 g"], 0.08) + [
        at("Per serve", 0.45, 0.1, 0.34), at("Per 100 g", 0.85, 0.1, 0.34),
      ]
      + row(["Energy", "1050 kJ (251 Cal)", "1750 kJ (418 Cal)"], 0.12)
    #expect(readsAs(LabelReading(turned(pieces, degrees: 5)), LabelReading(pieces)))
  }

  private func timed(_ pieces: [LabelPiece]) -> Duration {
    ContinuousClock().measure { _ = LabelReading(pieces) }
  }

  @Test func spendsNoTimeOnPiecesPastTheLimits() {
    let long = String(repeating: "word ", count: 20_000)
    let tooLong = (0..<200).map { _ in
      LabelPiece(long, left: 0.92, top: 0.1, width: 0.08, height: 0.03)
    }
    #expect(LabelReading(panel() + tooLong) == LabelReading(panel()))
    let tooMany = (0..<200_000).map { _ in
      LabelPiece("BEVERAG", left: 0.92, top: 0.1, width: 0.08, height: 0.03)
    }
    #expect(timed(panel() + tooLong) < .seconds(2))
    #expect(timed(panel() + tooMany) < .seconds(2))
  }

  @Test func levelsTallSpreadOutPiecesInTime() {
    let pieces = (0..<400).map { index in
      LabelPiece(
        "kJ", left: Double(index % 8) * 0.12, top: Double(index / 8) * 0.004, width: 0.02,
        height: 1)
    }
    #expect(timed(pieces) < Rules.labelReadingLimit)
  }

  @Test(arguments: [5.0, -5])
  func readsATiltedPanel(degrees: Double) {
    #expect(readsAs(LabelReading(turned(panel(), degrees: degrees)), LabelReading(panel())))
  }
}
