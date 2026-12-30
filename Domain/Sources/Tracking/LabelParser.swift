/// An amount of food or drink as a label gives it.
public struct LabelAmount: Hashable, Sendable {
  public enum Unit: Hashable, Sendable {
    case grams, millilitres
  }

  public let tenths: Int
  public let unit: Unit

  public init(tenths: Int, unit: Unit) {
    self.tenths = tenths
    self.unit = unit
  }
}

/// What was read from a nutrition panel. A figure is nil when it was not found, or when which
/// column it belongs to would be a guess.
public struct LabelReading: Equatable, Sendable {
  public enum Basis: Hashable, Sendable {
    case serving, per100
  }

  /// The number to put in front of the person.
  public struct Offered: Equatable, Sendable {
    public let energy: Energy
    public let basis: Basis
    /// Unless this is false, it must be confirmed or corrected before saving. It is false only
    /// when no check failed and a second figure on the label agrees with this one.
    public let needsChecking: Bool

    public init(energy: Energy, basis: Basis, needsChecking: Bool) {
      self.energy = energy
      self.basis = basis
      self.needsChecking = needsChecking
    }
  }

  public let servingSize: LabelAmount?
  public let perServing: Energy?
  public let per100: Energy?
  /// Whether `per100` is per 100 g or per 100 mL.
  public let per100Unit: LabelAmount.Unit?
  public let offered: Offered?

  public init(_ pieces: [LabelPiece]) {
    let rows = LabelToken.rows(of: pieces)
    let panel = Panel(rows)
    let serving = panel.column(.serving)
    let hundred = panel.column(.per100)
    let size = Self.servingSize(in: rows)
    servingSize = size
    perServing = serving.energy
    per100 = hundred.energy
    per100Unit = panel.per100Unit

    var isFailed = panel.isDoubtful || !serving.unitsAgree || !hundred.unitsAgree
    var doColumnsAgree = false
    if let figure = hundred.energy {
      isFailed = isFailed || figure == .zero || figure > Rules.mostEnergyPer100g
      if let portion = serving.energy, let size {
        doColumnsAgree =
          size.unit == panel.per100Unit
          // Both sides in thousandths of a kJ.
          && Self.isWithin(
            Rules.serveAgreementPercent, portion.kilojoules * 1000,
            of: figure.kilojoules * size.tenths)
        isFailed = isFailed || !doColumnsAgree
      }
    }
    let column = serving.energy == nil ? hundred : serving
    let isConfirmed = !isFailed && (doColumnsAgree || column.hasBothUnits)
    offered = column.energy.map {
      Offered(
        energy: $0, basis: serving.energy == nil ? .per100 : .serving,
        needsChecking: !isConfirmed)
    }
  }

  private static func isWithin(_ percent: Int, _ figure: Int, of expected: Int) -> Bool {
    abs(figure - expected) * 100 <= expected * percent
  }

  /// One column's energy, as printed in each unit.
  private struct Column {
    let kilojoules: Energy?
    let calories: Energy?

    var energy: Energy? { kilojoules ?? calories }
    var hasBothUnits: Bool { kilojoules != nil && calories != nil }
    var unitsAgree: Bool {
      guard let kilojoules, let calories else { return true }
      return isWithin(
        Rules.unitAgreementPercent, calories.kilojoules, of: kilojoules.kilojoules)
    }
  }

  /// The column headings, and the energy figures in the order printed.
  private struct Panel {
    private var headings: [Basis: Double] = [:]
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

    private var order: [Basis] {
      headings.sorted { $0.value < $1.value }.map(\.key)
    }

    /// A unit whose figures do not match the columns, one for one, is not used, and nothing else
    /// on the label is then taken on trust.
    var isDoubtful: Bool {
      figures.values.contains { $0.count != headings.count }
    }

    func column(_ basis: Basis) -> Column {
      func figure(_ unit: EnergyUnit) -> Energy? {
        guard let index = order.firstIndex(of: basis), let found = figures[unit],
          found.count == order.count
        else { return nil }
        return found[index]
      }
      return Column(kilojoules: figure(.kilojoules), calories: figure(.calories))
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

  private static func unit(_ token: LabelToken?) -> LabelAmount.Unit? {
    switch token?.word {
    case "g": .grams
    case "ml": .millilitres
    default: nil
    }
  }

  /// The one weight or volume printed after "serving size". Two different ones are no answer.
  private static func servingSize(in rows: [[LabelToken]]) -> LabelAmount? {
    var found: Set<LabelAmount> = []
    for row in rows {
      guard
        let start = row.indices.dropFirst().first(where: {
          row[$0].word == "size" && ["serve", "serving"].contains(row[$0 - 1].word)
        })
      else { continue }
      for index in start..<row.count - 1 {
        if let tenths = row[index].tenths, let unit = unit(row[index + 1]) {
          found.insert(LabelAmount(tenths: tenths, unit: unit))
        }
      }
    }
    guard found.count == 1, let size = found.first,
      (1...Rules.heaviestServeTenths).contains(size.tenths)
    else { return nil }
    return size
  }
}
