/// What the model says is printed on a nutrition panel, in its own words. Not to be trusted.
public struct LabelAnswer: Sendable {
  public let showsEnergy: Bool
  public let firstColumn: String
  public let secondColumn: String
  public let servingSize: String
  public let energyPerServing: String
  public let energyPer100: String

  public init(
    showsEnergy: Bool, firstColumn: String, secondColumn: String, servingSize: String,
    energyPerServing: String, energyPer100: String
  ) {
    self.showsEnergy = showsEnergy
    self.firstColumn = firstColumn
    self.secondColumn = secondColumn
    self.servingSize = servingSize
    self.energyPerServing = energyPerServing
    self.energyPer100 = energyPer100
  }

  /// No energy shown.
  public static let nothing = LabelAnswer(
    showsEnergy: false, firstColumn: "", secondColumn: "", servingSize: "", energyPerServing: "",
    energyPer100: "")
}

extension LabelReading {
  /// What the answer gives. It is to be checked however plain it looks, as the model can copy a
  /// figure wrongly or make one up.
  public init(_ answer: LabelAnswer) {
    func read(_ text: String) -> [LabelToken] {
      // A long one is left unread, as a cut could change a number.
      answer.showsEnergy && text.unicodeScalars.count <= Rules.longestLabelAnswer
        ? LabelToken.tokens(of: text, isCameraRead: false) : []
    }
    var serving = Self.energy(in: read(answer.energyPerServing))
    var hundred = Self.energy(in: read(answer.energyPer100))
    let size = Self.onlyServingSize(
      among: Set(Self.amounts(in: read(answer.servingSize))))
    // Unless a serve is 100, one figure in both columns was copied from one to the other, and
    // which of the two it belongs to is not known.
    if serving == hundred, let size, size.tenths != 1000 {
      (serving, hundred) = (nil, nil)
    }
    let units = Set(
      [answer.firstColumn, answer.secondColumn].flatMap { Self.amounts(in: read($0)) }
        .filter { $0.tenths == 1000 }.map(\.unit))
    self.init(
      unconfirmed: size, perServing: serving,
      per100: hundred.flatMap { $0 > .zero && $0 <= Rules.mostEnergyPer100g ? $0 : nil },
      per100Unit: units.count == 1 ? units.first : nil)
  }

  /// The energy of a field that holds nothing but figures, each with its unit after it. Any other
  /// word or mark, as in "less than 1 kJ", "9%" or "1 050 kJ", leaves it unread, as do two
  /// figures in one unit. A full stop or comma may only follow a unit or a bracket, as one before
  /// a number could change it.
  private static func energy(in tokens: [LabelToken]) -> Energy? {
    var found: [EnergyUnit: Energy] = [:]
    var index = 0
    while index < tokens.count {
      if isSeparator(at: index, of: tokens) {
        index += 1
        continue
      }
      guard index + 1 < tokens.count, let tenths = tokens[index].tenths,
        let unit = LabelPanel.energyUnit(tokens[index + 1]), found[unit] == nil,
        let energy = LabelPanel.energy(tenths: tenths, in: unit)
      else { return nil }
      found[unit] = energy
      index += 2
    }
    let column = LabelColumn(kilojoules: found[.kilojoules], calories: found[.calories])
    return column.unitsAgree ? column.energy : nil
  }

  private static func isSeparator(at index: Int, of tokens: [LabelToken]) -> Bool {
    guard case .mark(let mark) = tokens[index].kind else { return false }
    if "()/|;".unicodeScalars.contains(mark) { return true }
    guard ".,".unicodeScalars.contains(mark), index > 0 else { return false }
    let before = tokens[index - 1]
    return before.kind == .mark(")") || LabelPanel.energyUnit(before) != nil
  }
}
