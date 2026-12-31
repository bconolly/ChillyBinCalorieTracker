import FamilySharing
import Foundation

/// A draft of what is got from one picture, such as a label's food or a photo's foods.
protocol PictureDraft {
  associatedtype Proposal: Equatable & Sendable
  associatedtype Reason: Equatable & Sendable
  var state: DraftState<Proposal, Reason> { get }
  var attempt: DraftAttempt { get }
  func isAwaiting(_ attempt: DraftAttempt) -> Bool
  mutating func failed(_ error: any Error, for attempt: DraftAttempt)
  mutating func finish()
}

/// A screen's hold on the draft of one picture.
@MainActor protocol PictureKeeper: AnyObject {
  associatedtype Draft: PictureDraft
  var draft: Draft { get set }
  /// What was given, kept for the screen to show while it closes.
  var given: Draft.Proposal? { get set }
}

extension PictureKeeper {
  /// What there is to show: what is proposed, or what was just given.
  var shown: Draft.Proposal? {
    if case .proposed(let proposal) = draft.state { proposal } else { given }
  }

  /// Does nothing unless the draft is waiting for its picture to be read, so that what was
  /// changed is kept.
  func ask<Answer>(
    _ question: () async throws -> Answer, found: (Answer, DraftAttempt) -> Void
  ) async {
    guard draft.state == .analysing else { return }
    let attempt = draft.attempt
    do {
      let answer = try await question()
      // An answer the draft no longer waits for says nothing of what is shown.
      guard draft.isAwaiting(attempt) else { return }
      found(answer, attempt)
    } catch {
      draft.failed(error, for: attempt)
    }
  }

  /// Does nothing while there is nothing to give.
  func give() {
    let last = shown
    draft.finish()
    if draft.state == .given { given = last }
  }
}
