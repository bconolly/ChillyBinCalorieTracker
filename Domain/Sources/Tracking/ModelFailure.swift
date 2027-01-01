import FamilySharing

/// Why a food model gave no answer, in the app's own words, so that nothing of the model's own
/// error is kept.
public enum ModelFailure: Error, Equatable, Sendable {
  /// It is not on this phone or not ready, takes no pictures, or cannot take this request.
  case cannotBeAsked
  /// It would not answer about this picture.
  case declined
  case tookTooLong

  /// What the recogniser or asker gives for it. A model that will not answer gives `nothing`.
  public func answer<Answer>(declined nothing: Answer) throws -> Answer {
    switch self {
    case .cannotBeAsked: throw RecogniserUnavailable()
    case .declined: nothing
    case .tookTooLong: throw TimedOut()
    }
  }
}
