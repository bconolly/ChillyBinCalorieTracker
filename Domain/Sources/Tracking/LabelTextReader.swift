import Foundation

/// The bytes given as a picture cannot be opened as one.
public struct UnreadablePicture: Error, Equatable {
  public init() {}
}

/// Reads the text in a picture, on the phone.
public protocol LabelTextReader: Sendable {
  /// The text of a picture given as the bytes of an image file, the way up it was taken. Empty
  /// when there is no text in it. Throws `UnreadablePicture` when the bytes are not a picture, and
  /// `TimedOut` when it takes too long.
  func read(_ picture: Data) async throws -> [LabelPiece]
}
