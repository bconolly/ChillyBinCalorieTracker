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
    /// when no check failed and a second figure on the label agrees with this one. With one
    /// column read, its figures must also have come in cells of their own.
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
    var rows = LabelToken.rows(of: pieces)
    // Read again without the print beside the panel, which can sit in one of its rows.
    if let span = LabelPanel.span(of: rows) {
      rows = LabelToken.rows(of: pieces.filter { !LabelToken.isBeside(span, $0) })
    }
    let panel = LabelPanel(rows)
    let serving = panel.column(.serving)
    let hundred = panel.column(.per100)
    let size = Self.servingSize(in: rows, orElse: panel.headingAmounts)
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
          && (portion.kilojoules * 1000).isWithin(
            percent: Rules.serveAgreementPercent, of: figure.kilojoules * size.tenths)
        isFailed = isFailed || !doColumnsAgree
      }
    }
    let column = serving.energy == nil ? hundred : serving
    // Two columns vouch only for each other: kJ and Cal can agree in the wrong column.
    let isAlone = serving.energy == nil || hundred.energy == nil
    let isProven = isAlone ? column.hasBothUnits && !panel.hasWholeLines : doColumnsAgree
    let isConfirmed = !isFailed && isProven && !panel.hasUnknownHeading
    offered = column.energy.map {
      Offered(
        energy: $0, basis: serving.energy == nil ? .per100 : .serving,
        needsChecking: !isConfirmed)
    }
  }

  static func unit(_ token: LabelToken?) -> LabelAmount.Unit? {
    switch token?.word {
    case "g": .grams
    case "ml": .millilitres
    default: nil
    }
  }

  /// The one weight or volume printed after "serving size", or else in the column headings. Two
  /// different ones are no answer.
  private static func servingSize(
    in rows: [[LabelToken]], orElse headed: [LabelAmount]
  ) -> LabelAmount? {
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
    if found.isEmpty {
      found.formUnion(headed)
    }
    guard found.count == 1, let size = found.first,
      Rules.serveTenths.contains(size.tenths)
    else { return nil }
    return size
  }
}
