import Foundation
import TestSupport
import Testing
import Tracking

/// What a generated panel prints, per serve and then per 100 g.
private struct Panel {
  var serveTenths: Int?
  var kilojoules: [Int]
  var calories: [Int]?
  var isHundredFirst = false
  var isJoined = false
  var hasCaloriesBelow = false

  func pieces() -> [LabelPiece] {
    func ordered(_ cells: [String]) -> [String] {
      isHundredFirst ? cells.reversed() : cells
    }
    var energy = kilojoules.map { "\($0.groupedText) kJ" }
    var below: [String] = []
    if let calories {
      let cells = calories.map { "(\($0.groupedText) Cal)" }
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
    if let serveTenths {
      rows.insert(["Serving size: \(serveTenths / 10).\(serveTenths % 10) g"], at: 0)
    }
    return rows.enumerated().flatMap { row, cells in
      let cells = isJoined ? [cells.joined(separator: " ")] : cells
      return cells.enumerated().filter { !$0.element.isEmpty }.map { column, text in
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
  return panel
}

/// The three checks, worked out apart from the parser.
private func mayBeConfirmed(_ panel: Panel) -> Bool {
  let (serve, hundred) = (Double(panel.kilojoules[0]), Double(panel.kilojoules[1]))
  guard hundred > 0, hundred <= 3700 else { return false }
  if let tenths = panel.serveTenths {
    let expected = hundred * Double(tenths) / 1000
    guard abs(serve - expected) <= expected / 10 + 1e-9 else { return false }
  }
  for (calories, kilojoules) in zip(panel.calories ?? [], [serve, hundred]) {
    let inKilojoules = (Double(calories) * 4.184).rounded()
    guard abs(inKilojoules - kilojoules) <= kilojoules / 20 + 1e-9 else { return false }
  }
  return panel.serveTenths != nil || panel.calories != nil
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

  @Test func aNumberThatFailsACheckIsNeverOfferedAsConfirmed() {
    var confirmed = 0
    #expect(
      checkProperty(cases: 2000) { random in
        let panel = doubtfulPanel(&random)
        guard LabelReading(panel.pieces()).offered?.needsChecking == false else { return true }
        confirmed += 1
        return mayBeConfirmed(panel)
      })
    // Otherwise the property above would hold of nothing.
    #expect(confirmed > 100)
  }
}
