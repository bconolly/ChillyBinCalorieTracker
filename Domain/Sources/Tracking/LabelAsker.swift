import Foundation

/// Asks the phone's own model what a nutrition panel prints.
public protocol LabelAsker: Sendable {
  /// What is printed within `crop` of a picture given as the bytes of an image file, in fractions
  /// of it the way up it was taken. A model that declines, or whose answer cannot be understood,
  /// gives `LabelAnswer.nothing`, as the picture has been looked at and no energy was got from it.
  /// Throws `RecogniserUnavailable` when it cannot be asked, `TimedOut` when it takes too long
  /// and `UnreadablePicture` when the bytes are not a picture.
  func answer(for picture: Data, within crop: LabelCrop) async throws -> LabelAnswer
}
