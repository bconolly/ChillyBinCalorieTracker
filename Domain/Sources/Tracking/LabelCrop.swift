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
    let margin = Rules.labelCropMargin
    let (from, above) = (max(left - margin, 0), max(top - margin, 0))
    self.init(
      left: from, top: above, width: min(right + margin, 1) - from,
      height: min(bottom + margin, 1) - above)
  }

  /// What of a reach along one side is in the picture.
  private static func inside(_ start: Double, _ length: Double) -> (from: Double, to: Double)? {
    let (from, to) = (max(start, 0), min(start + length, 1))
    return start.isFinite && length.isFinite && from < to ? (from, to) : nil
  }
}
