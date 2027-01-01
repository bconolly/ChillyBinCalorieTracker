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
  public private(set) var offered: Offered?
  /// Whether nothing that was read speaks against anything else.
  private let agrees: Bool

  public init(_ pieces: [LabelPiece]) {
    // Once, so that the limits hold for every read, the one that finds the panel included.
    let pieces = LabelToken.readable(pieces)
    self = Self.settled(
      Self.read(pieces, levelling: true), against: Self.read(pieces, levelling: false),
      asPlaced: Self.asPlaced(pieces))
  }

  /// The pieces read just as they are: nothing levelled, and nothing left out.
  static func asPlaced(_ pieces: [LabelPiece]) -> LabelReading {
    LabelReading(rows: LabelToken.rows(of: pieces, levelling: false).rows, isLevelled: false)
  }

  static func read(_ pieces: [LabelPiece], levelling: Bool) -> LabelReading {
    var (rows, isLevelled) = LabelToken.rows(of: pieces, levelling: levelling)
    // Read again without the print beside the panel, which can sit in one of its rows.
    if let span = LabelPanel.span(of: rows) {
      (rows, isLevelled) = LabelToken.rows(
        of: pieces.filter { !LabelToken.isBeside(span, $0) }, levelling: levelling)
    }
    return LabelReading(rows: rows, isLevelled: isLevelled)
  }

  /// Which of two readings without the print beside the panel is offered, one of them levelled,
  /// and whether it stands. Levelling and leaving print out may each find a figure but never vouch
  /// for one: it is confirmed only where the pieces as placed, with nothing left out, confirm that
  /// same figure. Where the two readings offer different energies, it is that of the surer of
  /// them, or of two alike the one not levelled, and it is checked.
  private static func settled(
    _ levelled: LabelReading, against unlevelled: LabelReading, asPlaced: LabelReading
  ) -> LabelReading {
    func sureness(_ reading: LabelReading) -> Int {
      reading.offered?.needsChecking == false ? 2 : reading.agrees ? 1 : 0
    }
    var chosen = unlevelled
    var isContradicted = false
    if let ours = levelled.offered {
      if let theirs = unlevelled.offered {
        // One figure reads a little differently where only its Cal one was found.
        let isSameFigure =
          ours.basis == theirs.basis
          && theirs.energy.kilojoules.isWithin(
            percent: Rules.unitAgreementPercent, of: ours.energy.kilojoules)
        isContradicted = !isSameFigure
        let isLevelledTaken =
          isSameFigure
          ? theirs.needsChecking || !ours.needsChecking
          : sureness(levelled) > sureness(unlevelled)
        if isLevelledTaken { chosen = levelled }
      } else {
        chosen = levelled
      }
    }
    // The one place that decides what stays confirmed.
    let isVouched =
      !isContradicted && chosen.offered == unlevelled.offered && chosen.offered == asPlaced.offered
    return isVouched ? chosen : chosen.checked()
  }

  private func checked() -> LabelReading {
    var reading = self
    reading.offered = offered.map {
      Offered(energy: $0.energy, basis: $0.basis, needsChecking: true)
    }
    return reading
  }

  /// Figures that nothing on the label vouches for: any offered one has to be checked.
  init(
    unconfirmed servingSize: LabelAmount?, perServing: Energy?, per100: Energy?,
    per100Unit: LabelAmount.Unit?
  ) {
    self.servingSize = servingSize
    self.perServing = perServing
    self.per100 = per100
    self.per100Unit = per100Unit
    agrees = false
    offered = (perServing ?? per100).map {
      Offered(energy: $0, basis: perServing == nil ? .per100 : .serving, needsChecking: true)
    }
  }

  private init(rows: [[LabelToken]], isLevelled: Bool) {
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
    // A wrong tilt can put another row's bare figures, as of sodium, on the energy's row.
    agrees = !isFailed && !(isLevelled && panel.hasBareFigures)
    let isConfirmed = agrees && isProven && !panel.hasUnsureHeading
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
      found.formUnion(amounts(in: row[start...]))
    }
    if found.isEmpty {
      found.formUnion(headed)
    }
    return onlyServingSize(among: found)
  }

  /// Every weight or volume printed, as in "30 g".
  static func amounts(in tokens: some Collection<LabelToken>) -> [LabelAmount] {
    zip(tokens, tokens.dropFirst()).compactMap { number, measure in
      guard let tenths = number.tenths, let unit = unit(measure) else { return nil }
      return LabelAmount(tenths: tenths, unit: unit)
    }
  }

  /// The serving size, where `found` gives just one and it is in range.
  static func onlyServingSize(among found: Set<LabelAmount>) -> LabelAmount? {
    guard found.count == 1, let size = found.first,
      Rules.serveTenths.contains(size.tenths)
    else { return nil }
    return size
  }
}
