/// A piece of text read from a picture, and where it is. Positions are fractions of the picture's
/// width and height, from its top left corner.
public struct LabelPiece: Sendable {
  public let text: String
  public let left: Double
  public let top: Double
  public let width: Double
  public let height: Double

  public init(_ text: String, left: Double, top: Double, width: Double, height: Double) {
    self.text = text
    self.left = left
    self.top = top
    self.width = width
    self.height = height
  }
}

/// How far across the picture something reaches.
struct LabelSpan: Equatable {
  let from: Double
  let to: Double

  func overlaps(_ other: LabelSpan) -> Bool {
    from < other.to && other.from < to
  }

  /// Whether they overlap by more than the boxes of neighbours do.
  func crowds(_ other: LabelSpan) -> Bool {
    let shared = min(to, other.to) - max(from, other.from)
    let narrower = min(to - from, other.to - other.from)
    return overlaps(other) && shared >= Rules.neighbourOverlap * narrower
  }
}

/// A word, number or mark of a label, and where it is.
struct LabelToken {
  enum Kind: Equatable {
    case word(String)
    /// In tenths, or nil when the digits and separators could mean two things.
    case number(tenths: Int?)
    case mark(Unicode.Scalar)
  }

  let kind: Kind
  /// Worked out from its place in its piece's text, so only as good as an estimate.
  let span: LabelSpan
  let piece: Int
  let pieceSpan: LabelSpan

  var word: String? {
    if case .word(let word) = kind { word } else { nil }
  }

  var tenths: Int? {
    if case .number(let tenths) = kind { tenths } else { nil }
  }

  var isMark: Bool {
    if case .mark = kind { true } else { false }
  }

  var isNumber: Bool {
    if case .number = kind { true } else { false }
  }

  /// The pieces that are read. Only so much is, and a piece too long to be part of a panel is left
  /// out whole, as a cut could change a number.
  static func readable(_ pieces: [LabelPiece]) -> [LabelPiece] {
    pieces.prefix(Rules.mostLabelPieces)
      .filter { $0.text.unicodeScalars.count <= Rules.longestLabelPiece }
  }

  /// The rows of a label from the top down, each from left to right, and whether the pieces were
  /// levelled to find them. A row too long to be part of a panel is left out whole.
  static func rows(
    of pieces: [LabelPiece], levelling: Bool
  ) -> (rows: [[LabelToken]], isLevelled: Bool) {
    let upright = pieces.map { piece in
      let height = max(0, finite(piece.height))
      return (piece: piece, middle: finite(piece.top) + height / 2, height: height)
    }
    let slope = levelling ? tilt(of: upright) : 0
    let placed =
      upright.map { piece, middle, height in
        // The box round a tilted piece is as much higher as its text climbs across it.
        let width = max(0, finite(piece.width))
        return (
          piece: piece, middle: middle - slope * (finite(piece.left) + width / 2),
          height: max(height - abs(slope) * width, height / 2)
        )
      }
      .sorted {
        ($0.middle, finite($0.piece.left), $0.piece.text)
          < ($1.middle, finite($1.piece.left), $1.piece.text)
      }
    var rows: [[(number: Int, piece: LabelPiece, middle: Double, height: Double)]] = []
    for (number, next) in placed.enumerated() {
      if let first = rows.last?.first,
        abs(next.middle - first.middle) <= min(next.height, first.height) / 2
      {
        rows[rows.count - 1].append((number, next.piece, next.middle, next.height))
      } else {
        rows.append([(number, next.piece, next.middle, next.height)])
      }
    }
    let read = rows.map { row in
      row.sorted { finite($0.piece.left) < finite($1.piece.left) }.flatMap {
        tokens(in: $0.piece, number: $0.number)
      }
    }.filter { $0.count <= Rules.mostRowTokens }
    return (read, slope != 0)
  }

  /// How far text climbs or falls, as a share of the picture's height over its width, going by
  /// the slope that best lines up pieces set apart from one another. Only pieces near the energy
  /// count, as print elsewhere on a pack can slant its own way. None without clear evidence,
  /// so that a level label is read just as it is placed.
  private static func tilt(of pieces: [(piece: LabelPiece, middle: Double, height: Double)])
    -> Double
  {
    let energy = pieces.filter { piece, _, _ in
      tokens(in: piece, number: 0).contains { $0.word.map(energyWords.contains) ?? false }
    }.map(\.middle)
    let near = pieces.filter { piece in
      energy.contains { abs($0 - piece.middle) <= Rules.tiltReach }
    }
    let short = near.map { piece, middle, height in
      let width = max(0, finite(piece.width))
      return (across: finite(piece.left) + width / 2, middle: middle, height: height, width: width)
    }.filter {
      // Anything far outside the picture is damaged data, and no evidence.
      $0.width <= Rules.widestTiltPiece && abs($0.across) <= 2 && abs($0.middle) <= 2
        && $0.height <= 1
    }
    let steps = Int((Rules.mostTilt / Rules.tiltStep).rounded())
    var scores = [Double](repeating: 0, count: 2 * steps + 1)
    for (index, first) in short.enumerated() {
      for second in short.dropFirst(index + 1) {
        let run = abs(second.across - first.across)
        let rise = (second.middle - first.middle) * (second.across < first.across ? -1 : 1)
        let within = min(first.height, second.height) / 8
        guard run >= Rules.leastTiltRun, within > 0, abs(rise) <= Rules.mostTilt * run + within
        else {
          continue
        }
        let from = max(-steps, Int(((rise - within) / run / Rules.tiltStep).rounded(.up)))
        let to = min(steps, Int(((rise + within) / run / Rules.tiltStep).rounded(.down)))
        for step in stride(from: from, through: to, by: 1) {
          let miss = abs(rise - Double(step) * Rules.tiltStep * run)
          scores[step + steps] += max(0, 1 - miss / within)
        }
      }
    }
    // The gentlest of equals.
    let best = (-steps...steps).reduce(0) { best, step in
      (scores[step + steps], -abs(step)) > (scores[best + steps], -abs(best)) ? step : best
    }
    let slope = Double(best) * Rules.tiltStep
    let isClear = scores[best + steps] >= scores[steps] + Rules.leastTiltGain
    return isClear && abs(slope) >= Rules.leastTilt ? slope : 0
  }

  /// Print to one side of the panel, whose columns run across `panel`. Never a figure in energy
  /// units, a heading or a serving size, wherever it is.
  static func isBeside(_ panel: LabelSpan, _ piece: LabelPiece) -> Bool {
    let left = finite(piece.left)
    let right = left + max(0, finite(piece.width))
    guard left > panel.to + Rules.besidePanel || right < panel.from - Rules.besidePanel else {
      return false
    }
    return isOtherPrint(tokens(in: piece, number: 0))
  }

  /// Words that say nothing of the panel, which short scraps and figures are not.
  static func isOtherPrint(_ tokens: [LabelToken]) -> Bool {
    // A claim's number can come apart from its unit.
    if tokens.last(where: { !$0.isMark })?.isNumber == true { return false }
    let words = tokens.compactMap(\.word)
    // A unit that was misread or run into the next word still marks a figure as the panel's.
    let isOfPanel = words.contains { word in
      // A nutrient's name stays, as it shows that a "per serve" in its row may be a claim's.
      panelWords.contains(word) || nutrientWords.contains(word)
        || ["kj", "kil", "cal"].contains(where: word.hasPrefix)
    }
    // As in the claim "Protein 5 g": without it, the "per serve" after would head a column.
    let hasAmount = zip(tokens, tokens.dropFirst()).contains {
      $0.isNumber && ["g", "mg", "ml"].contains($1.word)
    }
    return !isOfPanel && !hasAmount && words.contains { $0.count >= 4 }
  }

  private static let energyWords: Set = ["energy", "calories", "kj", "kcal", "cal"]

  /// What a panel lists beside the energy, each by all the words it goes by.
  static let nutrientNames: [Set<String>] = [
    ["protein", "proteins"], ["fat", "fats", "saturated", "saturates"],
    ["carbohydrate", "carbohydrates"], ["sugar", "sugars"], ["fibre", "fibres", "fiber"],
    ["sodium"],
  ]

  static let nutrientWords: Set = nutrientNames.reduce(["energy"]) { $0.union($1) }

  private static let panelWords: Set = [
    "energy", "kcal", "per", "serve", "serving", "servings", "size",
  ]

  private static func finite(_ value: Double) -> Double {
    value.isFinite ? value : 0
  }

  /// Letters that a camera takes for digits. They count as digits only beside a real one.
  private static let misread: [Unicode.Scalar: Unicode.Scalar] = [
    "o": "0", "l": "1", "i": "1", "|": "1",
  ]

  /// The words, numbers and marks of text apart from its place. Only where a camera read it are
  /// letters ever taken for digits.
  static func tokens(of text: String, isCameraRead: Bool) -> [LabelToken] {
    let piece = LabelPiece(text, left: 0, top: 0, width: 0, height: 0)
    return tokens(in: piece, number: 0, misread: isCameraRead ? misread : [:])
  }

  private static func tokens(
    in piece: LabelPiece, number: Int, misread: [Unicode.Scalar: Unicode.Scalar] = Self.misread
  ) -> [LabelToken] {
    let scalars = Array(piece.text.lowercased().unicodeScalars)
    let left = finite(piece.left)
    let width = max(0, finite(piece.width))
    func across(_ place: Int) -> Double {
      left + width * Double(place) / Double(scalars.count)
    }
    let whole = LabelSpan(from: left, to: left + width)
    var tokens: [LabelToken] = []
    var index = 0
    func end(while holds: (Unicode.Scalar) -> Bool) -> Int {
      var end = index
      while end < scalars.count, holds(scalars[end]) { end += 1 }
      return end
    }
    func isDigit(_ scalar: Unicode.Scalar) -> Bool { "0"..."9" ~= scalar }
    while index < scalars.count {
      let scalar = scalars[index]
      let start = index
      let digits = end { isDigit($0) || misread[$0] != nil || $0 == "," || $0 == "." }
      let kind: Kind
      if scalars[index..<digits].contains(where: isDigit), scalar != ",", scalar != "." {
        var run = scalars[index..<digits].map { misread[$0] ?? $0 }
        // A full stop or comma after a number ends a phrase.
        while run.last == "." || run.last == "," { run.removeLast() }
        kind = .number(tenths: tenths(of: run))
        index = digits
      } else if scalar.properties.isAlphabetic {
        let after = end { $0.properties.isAlphabetic }
        var word = String.UnicodeScalarView()
        word.append(contentsOf: scalars[index..<after])
        kind = .word(String(word))
        index = after
      } else {
        index += 1
        if scalar.properties.isWhitespace { continue }
        kind = .mark(scalar)
      }
      let span = LabelSpan(from: across(start), to: across(index))
      tokens.append(LabelToken(kind: kind, span: span, piece: number, pieceSpan: whole))
    }
    return tokens
  }

  /// Reads "1050", "1,050" or "37.5". A comma only groups thousands, as on Australian labels.
  private static func tenths(of run: [Unicode.Scalar]) -> Int? {
    let parts = run.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2 else { return nil }
    let groups = parts[0].split(separator: ",", omittingEmptySubsequences: false)
    guard let first = groups.first, !first.isEmpty, groups.count == 1 || first.count <= 3,
      groups.dropFirst().allSatisfy({ $0.count == 3 })
    else { return nil }
    let whole = groups.joined()
    // Longer than any figure on a label, and short enough never to overflow.
    guard whole.count <= 7 else { return nil }
    var tenths = 0
    for digit in whole {
      tenths = tenths * 10 + Int(digit.value) - 48
    }
    var decimal = 0
    if parts.count == 2 {
      // Three or more digits after a full stop may be thousands written the European way.
      guard let digit = parts[1].first, parts[1].count <= 2,
        parts[1].allSatisfy({ "0"..."9" ~= $0 })
      else { return nil }
      decimal = Int(digit.value) - 48
    }
    return tenths * 10 + decimal
  }
}
