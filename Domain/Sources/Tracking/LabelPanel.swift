/// One column's energy, as printed in each unit.
struct LabelColumn {
  let kilojoules: Energy?
  let calories: Energy?

  var energy: Energy? { kilojoules ?? calories }
  var hasBothUnits: Bool { kilojoules != nil && calories != nil }
  var unitsAgree: Bool {
    guard let kilojoules, let calories else { return true }
    return calories.kilojoules.isWithin(
      percent: Rules.unitAgreementPercent, of: kilojoules.kilojoules)
  }
}

/// The column headings, and the energy figures in the order printed.
struct LabelPanel {
  private var headings: [LabelReading.Basis: Double] = [:]
  private(set) var per100Unit: LabelAmount.Unit?
  private var figures: [EnergyUnit: [Energy]] = [:]

  init(_ rows: [[LabelToken]]) {
    var isAmongEnergy = false
    var hasReachedEnergy = false
    for row in rows {
      if Self.startsEnergy(row) || (isAmongEnergy && Self.isOnlyFigures(row)) {
        isAmongEnergy = true
        hasReachedEnergy = true
        takeFigures(from: row)
      } else {
        isAmongEnergy = false
        // Below the energy row, "per serve" is part of a note, not a heading.
        if !hasReachedEnergy { takeHeadings(from: row) }
      }
    }
  }

  private var order: [LabelReading.Basis] {
    headings.sorted { $0.value < $1.value }.map(\.key)
  }

  /// A unit whose figures do not match the columns, one for one, is not used, and nothing else
  /// on the label is then taken on trust.
  var isDoubtful: Bool {
    figures.values.contains { $0.count != headings.count }
  }

  func column(_ basis: LabelReading.Basis) -> LabelColumn {
    func figure(_ unit: EnergyUnit) -> Energy? {
      guard let index = order.firstIndex(of: basis), let found = figures[unit],
        found.count == order.count
      else { return nil }
      return found[index]
    }
    return LabelColumn(kilojoules: figure(.kilojoules), calories: figure(.calories))
  }

  private mutating func takeHeadings(from row: [LabelToken]) {
    for (index, token) in row.enumerated() where token.word == "per" {
      let rest = row.dropFirst(index + 1).prefix(2)
      if ["serve", "serving"].contains(rest.first?.word) {
        headings[.serving] = headings[.serving] ?? token.across
      } else if rest.first?.tenths == 1000, let unit = LabelReading.unit(rest.last) {
        headings[.per100] = headings[.per100] ?? token.across
        per100Unit = per100Unit ?? unit
      }
    }
  }

  private mutating func takeFigures(from row: [LabelToken]) {
    for (index, token) in row.enumerated().dropLast() where token.isNumber {
      guard let unit = Self.energyUnit(row[index + 1]) else { continue }
      // A figure that cannot be read still takes its place, so that it is noticed.
      let previous = index > 0 ? row[index - 1] : nil
      guard let tenths = token.tenths, !Self.isPartOfANumber(previous, before: tenths),
        let energy = Energy(figure: (tenths + 5) / 10, in: unit), energy.fitsAMeal
      else {
        figures[unit, default: []] += [.zero, .zero, .zero]
        continue
      }
      figures[unit, default: []].append(energy)
    }
  }

  /// A sign, or digits that may be the thousands of this figure, as in "1 050".
  private static func isPartOfANumber(_ previous: LabelToken?, before tenths: Int) -> Bool {
    switch previous?.kind {
    case .mark("-"), .mark("<"): true
    case .number: tenths < 10_000
    default: false
    }
  }

  private static func energyUnit(_ token: LabelToken) -> EnergyUnit? {
    switch token.word {
    case "kj": .kilojoules
    case "cal", "kcal", "calories": .calories
    default: nil
    }
  }

  private static func isOnlyUnits(_ tokens: some Sequence<LabelToken>) -> Bool {
    tokens.allSatisfy { $0.word == nil || energyUnit($0) != nil }
  }

  /// "Energy" or "Calories" followed by figures, not by a sentence about them.
  private static func startsEnergy(_ row: [LabelToken]) -> Bool {
    guard let first = row.first?.word, first == "energy" || first == "calories" else {
      return false
    }
    return isOnlyUnits(row.dropFirst().prefix { !$0.isNumber })
  }

  private static func isOnlyFigures(_ row: [LabelToken]) -> Bool {
    row.contains(where: \.isNumber) && isOnlyUnits(row)
  }
}
