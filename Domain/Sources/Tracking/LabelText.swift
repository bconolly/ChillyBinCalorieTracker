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

  /// The rows of a label from the top down, each from left to right. Only so much is read, and a
  /// piece or row too long to be part of a panel is left out whole, as a cut could change a number.
  static func rows(of pieces: [LabelPiece]) -> [[LabelToken]] {
    let placed = pieces.prefix(Rules.mostLabelPieces)
      .filter { $0.text.unicodeScalars.count <= Rules.longestLabelPiece }
      .map { piece in
        let height = max(0, finite(piece.height))
        return (piece: piece, middle: finite(piece.top) + height / 2, height: height)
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
    return rows.map { row in
      row.sorted { finite($0.piece.left) < finite($1.piece.left) }.flatMap {
        tokens(in: $0.piece, number: $0.number)
      }
    }.filter { $0.count <= Rules.mostRowTokens }
  }

  private static func finite(_ value: Double) -> Double {
    value.isFinite ? value : 0
  }

  /// Letters that a camera takes for digits. They count as digits only beside a real one.
  private static let misread: [Unicode.Scalar: Unicode.Scalar] = [
    "o": "0", "l": "1", "i": "1", "|": "1",
  ]

  private static func tokens(in piece: LabelPiece, number: Int) -> [LabelToken] {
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
