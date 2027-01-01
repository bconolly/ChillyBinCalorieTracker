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
  private struct Heading {
    /// Nil when what the column is per was not understood. It still holds its place.
    let basis: LabelReading.Basis?
    let unit: LabelAmount.Unit?
    var span: LabelSpan
    let piece: Int
    /// What a serve weighs, where the heading says, as in "per 30 g serving".
    var amount: LabelAmount?
    /// Whether it is its piece's only heading, so that the piece shows where it is.
    var isAlone = true
    /// Whether its row names a nutrient, so that it may end a claim that has lost its amount.
    var isByNutrient = false
  }

  private struct Figure {
    /// Nil when it could not be read, so that it is noticed all the same.
    let energy: Energy?
    let span: LabelSpan
    let piece: Int
    /// Whether it came in a piece of its own, apart from any words.
    let isCell: Bool
    /// Whether no unit was printed by it, only by the row's name.
    var isBare = false
  }

  private var headings: [Heading] = []
  private var figures: [EnergyUnit: [Figure]] = [:]
  private var hasUnclearUnits = false

  init(_ rows: [[LabelToken]]) {
    var isAmongEnergy = false
    for row in rows {
      isAmongEnergy = Self.startsEnergy(row) || (isAmongEnergy && Self.isOnlyFigures(row))
      if isAmongEnergy { takeFigures(from: row, isNamed: Self.startsEnergy(row)) }
    }
    headings = Self.headings(above: rows.prefix { !Self.startsEnergy($0) })
  }

  /// From the leftmost to the rightmost of the headings, the energy's name and its figures.
  /// Nil without headings, when the panel's columns are not known.
  static func span(of rows: [[LabelToken]]) -> LabelSpan? {
    let above = headings(above: rows.prefix { !startsEnergy($0) })
    guard !above.isEmpty else { return nil }
    let ofEnergy = rows.filter(startsEnergy).flatMap { row in
      Dictionary(grouping: row, by: \.piece).values.filter { piece in
        !LabelToken.isOtherPrint(piece)
          && piece.contains { $0.isNumber || $0.word == "energy" || energyUnit($0) != nil }
      }.compactMap { $0.first?.pieceSpan }
    }
    let spans = above.map(\.span) + ofEnergy
    guard let from = spans.map(\.from).min(), let to = spans.map(\.to).max() else { return nil }
    return LabelSpan(from: from, to: to)
  }

  /// Whether a heading was not understood, or may be no heading at all.
  var hasUnsureHeading: Bool {
    headings.contains { $0.basis == nil || $0.isByNutrient }
  }

  var per100Unit: LabelAmount.Unit? {
    headings.lazy.compactMap(\.unit).first
  }

  var headingAmounts: [LabelAmount] {
    headings.compactMap(\.amount)
  }

  /// Whether a figure shared its piece with words, as where a row of the panel arrives whole.
  /// Its place is then a guess, and another figure lost from the row leaves no gap.
  var hasWholeLines: Bool {
    figures.values.joined().contains { !$0.isCell }
  }

  var hasBareFigures: Bool {
    figures.values.joined().contains(where: \.isBare)
  }

  /// A unit whose figures cannot each be put under a heading of their own is not used, and
  /// nothing else on the label is then taken on trust.
  var isDoubtful: Bool {
    hasUnclearUnits || figures.values.contains { columns(of: $0) == nil }
  }

  func column(_ basis: LabelReading.Basis) -> LabelColumn {
    func figure(_ unit: EnergyUnit) -> Energy? {
      hasUnclearUnits ? nil : figures[unit].flatMap { columns(of: $0) }?[basis]
    }
    return LabelColumn(kilojoules: figure(.kilojoules), calories: figure(.calories))
  }

  /// Which column each figure is in: by where it is, or, where one piece holds several headings
  /// or figures and their places in it are only guesses, by their order. Nil when unclear.
  private func columns(of figures: [Figure]) -> [LabelReading.Basis?: Energy]? {
    let isPlaced =
      headings.allSatisfy(\.isAlone) && Set(figures.map(\.piece)).count == figures.count
    let inOrder = headings.sorted { $0.span.from < $1.span.from }
    guard !headings.isEmpty, isPlaced || figures.count == headings.count else { return nil }
    var columns: [LabelReading.Basis?: Energy] = [:]
    for (index, figure) in figures.enumerated() {
      let under = isPlaced ? headingsOver(figure.span) : [inOrder[index]]
      guard let energy = figure.energy, under.count == 1, columns[under[0].basis] == nil else {
        return nil
      }
      columns[under[0].basis] = energy
    }
    return columns
  }

  /// The headings that a figure so placed is under. A neighbour's heading that it only just
  /// reaches does not count against its own.
  private func headingsOver(_ span: LabelSpan) -> [Heading] {
    let touched = headings.filter { $0.span.overlaps(span) }
    let own = touched.filter { $0.span.crowds(span) }
    return own.isEmpty ? touched : own
  }

  /// The headings of the nearest rows above the energy that have any. None when one is given
  /// twice or two are one above the other, as which column is which is then unclear.
  private static func headings(above rows: ArraySlice<[LabelToken]>) -> [Heading] {
    var found: [Heading] = []
    for row in rows.reversed() {
      let more = headings(in: row)
      if more.isEmpty && !found.isEmpty { break }
      found += more
    }
    let isUnclear = found.indices.contains { index in
      found[..<index].contains {
        $0.basis == found[index].basis || $0.span.crowds(found[index].span)
      }
    }
    return isUnclear ? [] : found
  }

  /// What a heading is made of. A sentence such as "5 g protein per serve" has other words.
  private static let headingWords: Set = [
    "per", "serve", "serving", "servings", "size", "g", "ml", "avg", "average", "quantity",
    "qty", "di", "daily", "intake", "nutrient", "nutrients", "typical", "values",
  ]

  private static func headings(in row: [LabelToken]) -> [Heading] {
    // Each piece is judged on its own, so that another cell of the row does not hide a heading.
    let others = Set(
      Dictionary(grouping: row, by: \.piece).filter { !mayHead($0.value) }.keys)
    var found: [Heading] = []
    var after = 0
    for (index, token) in row.enumerated()
    where token.word == "per" && !others.contains(token.piece) {
      guard let (heading, end) = heading(at: index, of: row, without: others) else { continue }
      // "%DI per serve" heads a column of percentages.
      let isShare =
        heading.basis == .serving
        && row[after..<index].contains {
          $0.piece == token.piece && ($0.kind == .mark("%") || $0.word == "di")
        }
      if isShare || isClaim(at: index, of: row, headingsEnd: after) { continue }
      after = end + 1
      var kept = heading
      // Only a nutrient before it: "Low sugar" to the right of a panel claims nothing.
      kept.isByNutrient = row[..<index].contains {
        $0.word.map(LabelToken.nutrientWords.contains) ?? false
      }
      found.append(kept)
    }
    for index in found.indices {
      found[index].isAlone = found.filter { $0.piece == found[index].piece }.count == 1
      if found[index].isAlone, let token = row.first(where: { $0.piece == found[index].piece }) {
        found[index].span = token.pieceSpan
      }
    }
    return found
  }

  /// Whether the "per" at `index` follows an amount that makes it a claim, whatever pieces they
  /// came in. An amount is not one's claim where it is the weight given after the heading that
  /// ends at `headingsEnd`, a serving size, or the amount of an earlier "per". Marks are passed
  /// over.
  private static func isClaim(at index: Int, of row: [LabelToken], headingsEnd: Int) -> Bool {
    let before = Array(row[..<index].indices.filter { !row[$0].isMark }.suffix(3))
    guard before.count >= 2 else { return false }
    let (number, unit) = (before[before.count - 2], before[before.count - 1])
    guard isAmount(row[number], row[unit]) else { return false }
    if before.count == 3, row[before[0]].word == "per" || before[0] < headingsEnd { return false }
    // As in "Serving size:" in the cell before, or "Serve size 2 biscuits (30g)".
    let isServingSize =
      before.count == 3 && row[before[0]].word == "size"
      || row.contains { $0.piece == row[number].piece && $0.word == "size" }
    return !isServingSize
  }

  /// False for other words, and for an amount before "per", as in the claim "5 g per serve".
  private static func mayHead(_ piece: [LabelToken]) -> Bool {
    guard piece.allSatisfy({ $0.word.map(headingWords.contains) ?? true }) else { return false }
    let before = piece.prefix { $0.word != "per" }
    guard before.count < piece.count else { return true }
    return !zip(before, before.dropFirst()).contains(where: isAmount)
  }

  private static func isAmount(_ number: LabelToken, _ unit: LabelToken) -> Bool {
    number.isNumber && (LabelReading.unit(unit) != nil || unit.word == "mg")
  }

  /// The heading that the "per" at `index` starts, and where it ends. Its words follow one
  /// another in the row: nothing is joined across a cell that is left out.
  private static func heading(
    at index: Int, of row: [LabelToken], without others: Set<Int>
  ) -> (Heading, end: Int)? {
    func token(_ offset: Int) -> LabelToken? {
      let place = index + offset
      guard place < row.count, !others.contains(row[place].piece) else { return nil }
      return row[place]
    }
    func isServe(_ offset: Int) -> Bool {
      ["serve", "serving"].contains(token(offset)?.word)
    }
    let basis: LabelReading.Basis?
    let length: Int
    var unit: LabelAmount.Unit?
    var amount: LabelAmount?
    if isServe(1) {
      (basis, length) = (.serving, 1)
    } else if token(1)?.tenths == 1000, let measure = LabelReading.unit(token(2)) {
      (basis, unit, length) = (.per100, measure, 2)
    } else if let tenths = token(1)?.tenths, let measure = LabelReading.unit(token(2)), isServe(3) {
      (basis, amount, length) = (.serving, LabelAmount(tenths: tenths, unit: measure), 3)
    } else if token(1)?.isNumber == true, LabelReading.unit(token(2)) != nil,
      index == 0 || row[index - 1].kind != .mark("(")
    {
      // Some other amount, or dirt on "100". In brackets it only says what a serve weighs.
      (basis, length) = (nil, 2)
    } else {
      return nil
    }
    let end = index + length
    let span = LabelSpan(from: row[index].span.from, to: row[end].span.to)
    let heading = Heading(
      basis: basis, unit: unit, span: span, piece: row[index].piece, amount: amount)
    return (heading, end)
  }

  private mutating func takeFigures(from row: [LabelToken], isNamed: Bool) {
    func unit(after index: Int) -> EnergyUnit? {
      index + 1 < row.count ? Self.energyUnit(row[index + 1]) : nil
    }
    let numbers = row.indices.filter { row[$0].isNumber }
    // A percentage or a weight is followed by what it is, unlike a figure with no unit.
    func isBare(_ index: Int) -> Bool {
      index + 1 == row.count || (row[index + 1].word == nil && row[index + 1].kind != .mark("%"))
    }
    let marked = numbers.filter { unit(after: $0) != nil }
    if marked.isEmpty {
      // As in "Energy (kJ) 1050 1750".
      let named = Set(row.prefix { !$0.isNumber }.compactMap(Self.energyUnit))
      guard isNamed, named.count == 1, let only = named.first else { return }
      for index in numbers where isBare(index) {
        take(at: index, of: row, in: only, to: index, isBare: true)
      }
      return
    }
    // In "kJ 850 Cal 203" each unit goes with the figure after it, not the one before. A word
    // after the last figure, as in "Cal 203 avg", does not change that.
    func isUnitless(_ index: Int) -> Bool {
      guard index + 1 < row.count else { return true }
      let next = row[index + 1]
      return unit(after: index) == nil && next.kind != .mark("%")
        && !["g", "mg", "ml"].contains(next.word)
    }
    func isAfterAUnit(_ index: Int) -> Bool {
      // Marks are passed over, as in "kJ: 850".
      let before = row[..<index].last { !$0.isMark }
      return before.flatMap(Self.energyUnit) != nil
    }
    if numbers.contains(where: { isUnitless($0) && isAfterAUnit($0) }) {
      hasUnclearUnits = true
    }
    for index in marked {
      if let unit = unit(after: index) {
        take(at: index, of: row, in: unit, to: index + 1)
      }
    }
  }

  private mutating func take(
    at index: Int, of row: [LabelToken], in unit: EnergyUnit, to end: Int, isBare: Bool = false
  ) {
    let token = row[index]
    let previous = index > 0 ? row[index - 1] : nil
    var energy: Energy?
    if let tenths = token.tenths, !Self.isPartOfANumber(previous, before: tenths) {
      energy = Self.energy(tenths: tenths, in: unit)
    }
    // A cell of figures alone shows where its column is better than a place in its text.
    // "Calories" reads as a unit, but at the start of a piece it is the name of the row.
    let words = row.filter { $0.piece == token.piece }
    let isCell =
      words.first { !$0.isMark }?.word != "calories" && Self.isOnlyUnits(words)
    let span = isCell ? token.pieceSpan : LabelSpan(from: token.span.from, to: row[end].span.to)
    let figure = Figure(
      energy: energy, span: span, piece: token.piece, isCell: isCell, isBare: isBare)
    figures[unit, default: []].append(figure)
  }

  /// A sign, or digits that may be the thousands of this figure, as in "1 050".
  private static func isPartOfANumber(_ previous: LabelToken?, before tenths: Int) -> Bool {
    switch previous?.kind {
    case .mark("-"), .mark("<"): true
    case .number(let thousands): (thousands ?? 0) < 1000 && tenths < 10_000
    default: false
    }
  }

  /// A printed figure as whole energy, or nil where it is more than a meal can have.
  static func energy(tenths: Int, in unit: EnergyUnit) -> Energy? {
    Energy(figure: (tenths + 5) / 10, in: unit).flatMap { $0.fitsAMeal ? $0 : nil }
  }

  static func energyUnit(_ token: LabelToken) -> EnergyUnit? {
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
