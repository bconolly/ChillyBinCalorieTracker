import Foundation

/// The bytes given as a picture cannot be opened as one.
public struct UnreadablePicture: Error, Equatable {
  public init() {}
}

/// How closely a picture is looked at.
public enum LabelTextDetail: Sendable {
  /// For small print, as on a photo of a whole packet.
  case full
  /// A smaller copy, to find a nutrition panel. On smeared or large print it finds a panel's
  /// words that the full one misses: 37 of 38 panels against 34 in a try-out.
  case quick

  /// The longest side the picture is decoded at, in pixels.
  public var longestSide: Int {
    switch self {
    case .full: Rules.longestPictureSide
    case .quick: Rules.quickPictureSide
    }
  }
}

/// Reads the text in a picture, on the phone.
public protocol LabelTextReader: Sendable {
  /// The text of a picture given as the bytes of an image file, the way up it was taken. Empty
  /// when there is no text in it. Throws `UnreadablePicture` when the bytes are not a picture, and
  /// `TimedOut` when it takes too long.
  func read(_ picture: Data, detail: LabelTextDetail) async throws -> [LabelPiece]
}

extension LabelTextReader {
  /// The full read.
  public func read(_ picture: Data) async throws -> [LabelPiece] {
    try await read(picture, detail: .full)
  }
}
