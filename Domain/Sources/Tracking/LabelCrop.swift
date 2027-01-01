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
  /// or a book beside a meal has some of a panel's letters: whole words count, and the energy has
  /// to be named among them.
  public static func showsPanel(_ pieces: [LabelPiece]) -> Bool {
    let found = LabelToken.readable(pieces).map { LabelToken.tokens(of: $0.text) }
      .filter(hasPanelWord)
    return found.count >= Rules.leastPanelPieces
      && found.joined().contains {
        LabelPanel.energyUnit($0) != nil || $0.word?.hasPrefix("energy") == true
      }
  }

  private static let cropMarks = [
    "nutrition", "serv", "energy", "protein", "fat", "carb", "sugar", "sodium", "per 100", "kj",
  ]
  /// Other words start with these too, as "fatigue" and "carbonara" do.
  private static let panelWholeWords: Set = ["fat", "fats", "carb", "carbs", "kj"]
  private static let panelWordStarts = [
    "nutrition", "serv", "energy", "protein", "carbohydrate", "sugar", "sodium",
  ]

  private static func hasPanelWord(_ tokens: [LabelToken]) -> Bool {
    tokens.compactMap(\.word).contains { word in
      panelWholeWords.contains(word) || panelWordStarts.contains(where: word.hasPrefix)
    } || zip(tokens, tokens.dropFirst()).contains { $0.word == "per" && $1.tenths == 1000 }
  }
}
