import Foundation
import TestSupport
import Testing

@testable import Tracking

/// What a generated panel prints, per serve and then per 100 g.
private struct Panel {
  var serveTenths: Int?
  var kilojoules: [Int]
  var calories: [Int]?
  var isHundredFirst = false
  var isJoined = false
  var hasCaloriesBelow = false
  /// The cells of a row above the panel.
  var note: [String]?
  /// Cells of the table that the camera missed, by row and column. Nothing is missed from a row
  /// that arrives whole, where there is no telling which column was lost.
  var missed: Set<[Int]> = []
  var usesFullStops = false

  func pieces() -> [LabelPiece] {
    func ordered(_ cells: [String]) -> [String] {
      isHundredFirst ? cells.reversed() : cells
    }
    func written(_ figure: Int) -> String {
      usesFullStops
        ? figure.groupedText.replacingOccurrences(of: ",", with: ".") : figure.groupedText
    }
    var energy = kilojoules.map { "\(written($0)) kJ" }
    var below: [String] = []
    if let calories {
      let cells = calories.map { "(\(written($0)) Cal)" }
      if hasCaloriesBelow {
        below = ordered(cells)
      } else {
        energy = zip(energy, cells).map { "\($0) \($1)" }
      }
    }
    var rows = [
      ["", ""] + ordered(["Per serve", "Per 100 g"]), ["Energy", ""] + ordered(energy),
      ["", ""] + below, ["Protein", "", "6.0 g", "10.0 g"],
    ]
    if let note {
      rows.insert(note, at: 0)
    }
    if let serveTenths {
      rows.insert(["Serving size: \(serveTenths / 10).\(serveTenths % 10) g"], at: 0)
    }
    return rows.enumerated().flatMap { row, cells in
      let cells = isJoined ? [cells.joined(separator: " ")] : cells
      return cells.enumerated().filter {
        !$0.element.isEmpty && (isJoined || !missed.contains([row, $0.offset]))
      }.map { column, text in
        LabelPiece(
          text, left: 0.2 * Double(column), top: 0.05 * Double(row), width: 0.18, height: 0.03)
      }
    }
  }
}

/// A panel whose figures all agree, in any of its layouts.
private func soundPanel(_ random: inout SeededGenerator) -> Panel {
  // High enough that rounding to a whole kJ or Cal stays well inside the checks.
  let hundred = Int.random(in: 400...Rules.mostEnergyPer100g.kilojoules, using: &random)
  let tenths = Int.random(in: 200...5000, using: &random)
  let serve = (hundred * tenths + 500) / 1000
  let figures = [serve, hundred]
  return Panel(
    serveTenths: tenths, kilojoules: figures,
    calories: Bool.random(using: &random)
      ? figures.map { Energy(kilojoules: $0)!.calories } : nil,
    isHundredFirst: .random(using: &random), isJoined: .random(using: &random),
    hasCaloriesBelow: .random(using: &random))
}

/// A sound panel with figures moved about, often to either side of a limit, or left out.
private func doubtfulPanel(_ random: inout SeededGenerator) -> Panel {
  var panel = soundPanel(&random)
  func moved(_ figure: Int, _ random: inout SeededGenerator) -> Int {
    switch Int.random(in: 0..<4, using: &random) {
    case 0: Int(Double(figure) * .random(in: 0.85...1.15, using: &random))
    case 1: Int.random(in: 0...6000, using: &random)
    default: figure
    }
  }
  panel.kilojoules = panel.kilojoules.map { moved($0, &random) }
  panel.calories = panel.calories?.map { moved($0, &random) }
  if Int.random(in: 0..<4, using: &random) == 0 { panel.serveTenths = nil }
  if Bool.random(using: &random) {
    panel.note = [
      ["Less than 5 g sugar per 100 g"], ["Contains 5 g protein per serve"], ["Serve with milk"],
      ["Protein", "", "5 g per serve"], ["", "Per", "biscuit", "100 g"], ["", "5 g per 100 g"],
      ["Protein", "5 g", "per serve"],
    ].randomElement(using: &random)!
  }
  // Headings, the Energy label and figures alike.
  for row in 0..<6 {
    for column in 0..<4 where Int.random(in: 0..<8, using: &random) == 0 {
      panel.missed.insert([row, column])
    }
  }
  // A whole column, heading and all, as when the edge of a packet is out of the picture.
  if Int.random(in: 0..<4, using: &random) == 0 {
    let column = Int.random(in: 2...3, using: &random)
    panel.missed.formUnion((0..<6).map { [$0, column] })
  }
  panel.usesFullStops = Int.random(in: 0..<4, using: &random) == 0
  return panel
}

/// Whether `reading` may offer its number as read: it is the figure printed for its own column,
/// and the checks, worked out apart from the parser, pass.
private func mayBeConfirmed(_ reading: LabelReading, of panel: Panel) -> Bool {
  guard let offered = reading.offered else { return false }
  let column = offered.basis == .serving ? 0 : 1
  let figure = Energy(kilojoules: panel.kilojoules[column])!
  let fromCalories = panel.calories.flatMap { Energy(calories: $0[column]) }
  guard offered.energy == figure || offered.energy == fromCalories else { return false }
  func isNear(_ read: Energy, _ kilojoules: Double, within share: Double) -> Bool {
    abs(Double(read.kilojoules) - kilojoules) <= kilojoules * share + 1e-9
  }
  if let hundred = reading.per100 {
    guard hundred.kilojoules > 0, hundred.kilojoules <= 3700 else { return false }
  }
  let isBoth = reading.perServing != nil && reading.per100 != nil
  if let serve = reading.perServing, let hundred = reading.per100, let size = reading.servingSize {
    let expected = Double(hundred.kilojoules) * Double(size.tenths) / 1000
    guard isNear(serve, expected, within: 0.1) else { return false }
  }
  // Two columns vouch only for each other, and one only by its two units.
  if isBoth { return reading.servingSize != nil }
  guard let fromCalories else { return false }
  return isNear(fromCalories, Double(figure.kilojoules), within: 0.05)
}

private func isAsPlaced(_ reading: LabelReading, seen: [LabelPiece]) -> Bool {
  LabelReading.asPlaced(LabelToken.readable(seen)).offered == reading.offered
}

/// Reads many generated pictures of panels. Nothing is confirmed of one, right or wrong, that the
/// pieces as placed, with nothing left out, do not confirm.
private func confirmsOnlyWhatIsAsPlaced(
  _ name: String = #function, of picture: (inout SeededGenerator) -> [LabelPiece]
) {
  var confirmed = 0
  #expect(
    checkProperty(name, cases: 2000) { random in
      let seen = picture(&random)
      let reading = LabelReading(seen)
      guard reading.offered?.needsChecking == false else { return true }
      confirmed += 1
      return isAsPlaced(reading, seen: seen)
    })
  // Otherwise the property above would hold of nothing.
  #expect(confirmed > 100)
}

/// Print such as sits to the right of a panel.
private func beside(_ random: inout SeededGenerator, top: Double) -> LabelPiece {
  LabelPiece(
    ["2 BEVERAG", "MADE IN AI", "FL", "3043, AUST", "10 c REFUND", "1800 244 MARKS"]
      .randomElement(using: &random)!,
    left: .random(in: 0.85...0.9, using: &random), top: top, width: 0.1, height: 0.03)
}

private let alphabet: [String] = [
  "Energy", "energy", "Calories", "Per", "serve", "serving", "size", "100", "g", "mL", "kJ",
  "Cal", "kcal", "%", "DI", " ", " ", " ", ",", ".", "-", "<", "(", ")", "0", "1", "5", "9",
  "000", "99999999999999999999", "o", "l", "i", "|", "\n", "\u{0}", "\u{301}", "\u{200D}",
  "\u{202E}", "\u{660}", "\u{FF11}", "\u{BD}", "İ", "ß", "寿", "🏴",
]

private func anyPieces(_ random: inout SeededGenerator) -> [LabelPiece] {
  let places = [0, 0.1, 0.5, 0.52, 1, -1, 1e308, .infinity, -.infinity, .nan]
  func place(_ random: inout SeededGenerator) -> Double {
    places.randomElement(using: &random)!
  }
  return (0..<Int.random(in: 0...12, using: &random)).map { _ in
    let text = (0..<Int.random(in: 0...30, using: &random)).map { _ in
      alphabet.randomElement(using: &random)!
    }.joined()
    return LabelPiece(
      text, left: place(&random), top: place(&random), width: place(&random),
      height: place(&random))
  }
}

struct LabelParserPropertyTests {
  @Test func neverCrashesOnAnyText() {
    #expect(
      checkProperty(cases: 2000) { random in
        let reading = LabelReading(anyPieces(&random))
        return reading.offered == nil || reading.perServing != nil || reading.per100 != nil
      })
  }

  @Test func aGeneratedLabelReadsBackItsOwnNumbers() {
    #expect(
      checkProperty { random in
        let panel = soundPanel(&random)
        let reading = LabelReading(panel.pieces())
        return reading.servingSize == LabelAmount(tenths: panel.serveTenths!, unit: .grams)
          && reading.perServing == Energy(kilojoules: panel.kilojoules[0])
          && reading.per100 == Energy(kilojoules: panel.kilojoules[1])
          && reading.offered?.basis == .serving && reading.offered?.needsChecking == false
      })
  }

  private func neverConfirmsAFailedCheck(seed: UInt64) {
    var confirmed = 0
    var confirmedAlone = 0
    #expect(
      checkProperty(cases: 2000, seed: seed) { random in
        let panel = doubtfulPanel(&random)
        let reading = LabelReading(panel.pieces())
        guard reading.offered?.needsChecking == false else { return true }
        confirmed += 1
        if reading.perServing == nil || reading.per100 == nil { confirmedAlone += 1 }
        return mayBeConfirmed(reading, of: panel)
      })
    // Otherwise the property above would hold of nothing.
    #expect(confirmed > 100)
    #expect(confirmedAlone > 10)
  }

  @Test func aNumberThatFailsACheckIsNeverOfferedAsConfirmed() {
    neverConfirmsAFailedCheck(seed: propertySeed())
  }

  /// These cases hold a claim whose amount was lost, leaving "per serve" to look like a heading.
  @Test func aClaimThatLostItsAmountConfirmsNothing() {
    neverConfirmsAFailedCheck(seed: 10_538_952_267_187_771_373)
  }

  /// The tilt and the print's slant are each their own, so either can outvote the other.
  @Test func tiltAndSlantedPrintConfirmOnlyWhatThePiecesAsPlacedDo() {
    confirmsOnlyWhatIsAsPlaced { random in
      let panel = doubtfulPanel(&random)
      let slope = Double.random(in: -0.15...0.15, using: &random)
      let top = Double.random(in: 0.4...0.8, using: &random)
      let print = (0..<Int.random(in: 0...10, using: &random)).map { index in
        let left = 0.08 * Double(index)
        return LabelPiece(
          "Meadow", left: left, top: top + slope * left, width: 0.05, height: 0.03)
      }
      let degrees = Double.random(in: -5...5, using: &random)
      return turned(panel.pieces() + print, degrees: degrees)
    }
  }

  /// Print that slants from just under the energy down, a second row in kJ, a claim of the energy
  /// per 100 g beside or below the panel, and pieces lost. Neither levelling nor leaving
  /// print out vouches for any of it.
  @Test func nothingWrongIsConfirmedThatThePiecesAsPlacedDoNotConfirm() {
    confirmsOnlyWhatIsAsPlaced { random in
      let panel = doubtfulPanel(&random)
      var pieces = panel.pieces()
      let energy = pieces.first { $0.text == "Energy" }?.top ?? 0.1
      func add(_ text: String, _ left: Double, _ top: Double, _ width: Double) {
        pieces.append(LabelPiece(text, left: left, top: top, width: width, height: 0.03))
      }
      if Bool.random(using: &random) {
        let row = energy + .random(in: 0.03...0.1, using: &random)
        add("From fat", 0, row, 0.18)
        add("\(Int.random(in: 100...900, using: &random)) kJ", 0.4, row, 0.18)
        add("\(Int.random(in: 100...900, using: &random)) kJ", 0.6, row, 0.18)
      }
      if Bool.random(using: &random) {
        let left = Double.random(in: 0.4...0.8, using: &random)
        let top = energy + .random(in: 0.05...0.25, using: &random)
        let claim = panel.kilojoules[1]
        add("\(claim) kJ (\(Energy(kilojoules: claim)?.calories ?? 0) Cal)", left, top, 0.18)
        add("per 100 g", left, top + 0.035, 0.1)
      }
      let slope = Double.random(in: -0.15...0.15, using: &random)
      let top = energy + .random(in: 0.02...0.6, using: &random)
      for index in 0..<Int.random(in: 0...10, using: &random) {
        let left = 0.09 * Double(index)
        add("Meadow", left, top + slope * left, 0.06)
      }
      pieces = pieces.filter { _ in Int.random(in: 0..<12, using: &random) > 0 }
      let degrees = Double.random(in: -5...5, using: &random)
      return turned(pieces, degrees: degrees)
    }
  }

  @Test func aTiltOfUpToFiveDegreesChangesNothing() {
    #expect(
      checkProperty { random in
        let pieces = soundPanel(&random).pieces()
        let degrees = Double.random(in: -5...5, using: &random)
        return readsAs(LabelReading(turned(pieces, degrees: degrees)), LabelReading(pieces))
      })
  }

  @Test func printBesideThePanelChangesNothing() {
    #expect(
      checkProperty { random in
        let pieces = soundPanel(&random).pieces()
        let print = (0..<Int.random(in: 1...6, using: &random)).map { _ in
          beside(&random, top: .random(in: 0...0.35, using: &random))
        }
        return readsAs(LabelReading(pieces + print), LabelReading(pieces))
      })
  }

  @Test func printBesideThePanelButInNoRowOfItChangesNothing() {
    #expect(
      checkProperty { random in
        let pieces = soundPanel(&random).pieces()
        let foot = pieces.map { $0.top + $0.height }.max()!
        let print = (0..<Int.random(in: 1...6, using: &random)).map { _ in
          let top = Bool.random(using: &random) ? -0.3 : foot + 0.02
          return beside(&random, top: top + .random(in: 0...0.2, using: &random))
        }
        return LabelReading(pieces + print) == LabelReading(pieces)
      })
  }

  @Test func aHeadingNotUnderstoodAlwaysNeedsChecking() {
    #expect(
      checkProperty { random in
        let panel = soundPanel(&random)
        let tenths = Int.random(in: 10...9990, using: &random)
        guard tenths != 1000 else { return true }
        let heading = "Per \(tenths / 10).\(tenths % 10) g"
        let pieces = panel.pieces().map { piece in
          LabelPiece(
            piece.text.replacingOccurrences(of: "Per 100 g", with: heading), left: piece.left,
            top: piece.top, width: piece.width, height: piece.height)
        }
        let reading = LabelReading(pieces)
        return reading.per100 == nil && reading.offered?.needsChecking != false
      })
  }
}
