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
  ("3043, AUST", 0.879, 0.496, 0.118, 0.030),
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
  ("1800 244 0", 0.879, 0.638, 0.118, 0.024),
  ("963", 0.000, 0.659, 0.144, 0.041),
  ("SODIUM", 0.255, 0.663, 0.109, 0.030),
  ("90 mg", 0.503, 0.659, 0.089, 0.026),
  ("24 mg", 0.672, 0.655, 0.089, 0.026),
  ("30018614 10c REFUNDAT COLLECTION DEPOTS/POINTS IN www", -0.002, 0.675, 0.998, 0.083),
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

  @Test(arguments: [0.0, 3, -3])
  func confirmsTheCanLabelWithItsDirtGone(degrees: Double) {
    let reading = LabelReading(turned(canPieces(heading: "PER 100 mL"), degrees: degrees))
    #expect(reading.per100 == kilojoules(10))
    #expect(reading.offered == offered(needsChecking: false))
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
    #expect(LabelReading(panel() + [print]) == LabelReading(panel()))
  }

  @Test(arguments: ["1750 kJ", "2", "1750 kJoules"])
  func aFigureBesideThePanelStillCounts(figure: String) {
    let beside = LabelPiece(figure, left: 0.9, top: 0.1, width: 0.09, height: 0.03)
    #expect(LabelReading(panel() + [beside]).offered?.needsChecking != false)
  }

  @Test(arguments: [5.0, -5])
  func readsATiltedPanel(degrees: Double) {
    #expect(LabelReading(turned(panel(), degrees: degrees)) == LabelReading(panel()))
  }
}
