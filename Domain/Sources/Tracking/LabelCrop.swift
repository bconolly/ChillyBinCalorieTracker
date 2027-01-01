/// The part of a picture that has its words in it, in fractions of its width and height, so that a
/// label is shown without what is around the packet.
public struct LabelCrop: Equatable, Sendable {
  public let left: Double
  public let top: Double
  public let width: Double
  public let height: Double

  public static let whole = LabelCrop(left: 0, top: 0, width: 1, height: 1)

  private init(left: Double, top: Double, width: Double, height: Double) {
    self.left = left
    self.top = top
    self.width = width
    self.height = height
  }

  /// Round every word of `pieces` that is in the picture, with a margin. The whole picture where
  /// none is.
  public init(_ pieces: [LabelPiece]) {
    self.init(round: pieces, across: Rules.labelCropMargin, down: Rules.labelCropMargin)
  }

  private init(round pieces: [LabelPiece], across sideways: Double, down upright: Double) {
    var (left, top, right, bottom) = (1.0, 1.0, 0.0, 0.0)
    for piece in pieces {
      guard let across = Self.inside(piece.left, piece.width),
        let down = Self.inside(piece.top, piece.height)
      else { continue }
      (left, right) = (min(left, across.from), max(right, across.to))
      (top, bottom) = (min(top, down.from), max(bottom, down.to))
    }
    guard left < right, top < bottom else {
      self = .whole
      return
    }
    let (from, above) = (max(left - sideways, 0), max(top - upright, 0))
    self.init(
      left: from, top: above, width: min(right + sideways, 1) - from,
      height: min(bottom + upright, 1) - above)
  }

  /// What of a reach along one side is in the picture.
  private static func inside(_ start: Double, _ length: Double) -> (from: Double, to: Double)? {
    let (from, to) = (max(start, 0), min(start + length, 1))
    return start.isFinite && length.isFinite && from < to ? (from, to) : nil
  }
}

/// Telling a nutrition panel from the rest of what is printed in a picture.
extension LabelCrop {
  /// Round the words of a nutrition panel, with the whole picture where too few are found to tell
  /// where one is. A word counts wherever its letters are, as the model read best from crops so
  /// made: a crop a little too wide does no harm.
  public static func panel(of pieces: [LabelPiece]) -> LabelCrop {
    let found = LabelToken.readable(pieces).filter { piece in
      let text = piece.text.lowercased()
      return cropMarks.contains { text.contains($0) }
    }
    guard found.count >= Rules.leastPanelPieces else { return .whole }
    return LabelCrop(
      round: found, across: Rules.panelCropMarginAcross, down: Rules.panelCropMarginDown)
  }

  /// Whether the picture shows a nutrition panel. Stricter than finding where to cut, as a menu
  /// beside a meal gives its energy too: the energy has to be named, and two different things that
  /// a panel says, whether nutrients it lists or what its title and headings say.
  public static func showsPanel(_ pieces: [LabelPiece]) -> Bool {
    let found = signs(in: pieces)
    return found.namesEnergy && found.count >= Rules.leastPanelSigns
  }

  /// Whether there is any sign of a panel at all: the energy, a nutrient, or a title or heading.
  /// With none, asking the model would take its time and could only get a made up figure.
  static func hintsAtPanel(_ pieces: [LabelPiece]) -> Bool {
    let found = signs(in: pieces)
    return found.namesEnergy || found.count > 0
  }

  /// Whether the energy is named, and how many different other things a panel says are there.
  private static func signs(in pieces: [LabelPiece]) -> (namesEnergy: Bool, count: Int) {
    let read = LabelToken.readable(pieces).map {
      LabelToken.tokens(of: $0.text, isCameraRead: true)
    }
    let words = Set(read.joined().compactMap(\.word))
    let namesEnergy =
      words.contains("energy") || read.joined().contains { LabelPanel.energyUnit($0) != nil }
    let nutrients = LabelToken.nutrientNames.filter { !words.isDisjoint(with: $0) }
    let headings = Set(
      read.flatMap { tokens in tokens.indices.compactMap { PanelHeading(at: $0, of: tokens) } })
    return (namesEnergy, nutrients.count + headings.count)
  }

  private static let cropMarks = [
    "nutrition", "serv", "energy", "protein", "fat", "carb", "sugar", "sodium", "per 100", "kj",
  ]
}

/// What a panel says of itself, each counted once however often it is printed.
private enum PanelHeading {
  case title, perServing, per100, servingSize

  /// The one that starts at `index` of a piece's tokens.
  init?(at index: Int, of tokens: [LabelToken]) {
    func token(_ offset: Int) -> LabelToken? {
      tokens.indices.contains(index + offset) ? tokens[index + offset] : nil
    }
    switch (token(0)?.word, token(1)?.word) {
    case ("nutrition", _): self = .title
    case ("per", "serve"), ("per", "serving"): self = .perServing
    case ("serve", "size"), ("serving", "size"), ("servings", "per"): self = .servingSize
    case ("per", _) where token(1)?.tenths == 1000 && LabelReading.unit(token(2)) != nil:
      self = .per100
    default: return nil
    }
  }
}
