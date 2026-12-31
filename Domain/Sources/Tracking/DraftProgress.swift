import FamilySharing
import Foundation

/// One go at reading a picture, so that an answer that comes late is known for what it is.
public struct DraftAttempt: Hashable, Sendable {
  private let id = UUID()
}

/// Where food being got from a picture has got to.
public enum DraftState<Proposal: Equatable & Sendable, Reason: Equatable & Sendable>:
  Equatable, Sendable
{
  case analysing
  case proposed(Proposal)
  case unavailable(Reason)
  case discarded
  /// The food is in the meal.
  case given
}

/// The moves between those states, for every draft. Only the moves listed for each state do
/// anything.
struct DraftProgress<Proposal: Equatable & Sendable, Reason: Equatable & Sendable>: Sendable {
  private(set) var state = DraftState<Proposal, Reason>.analysing
  private(set) var attempt = DraftAttempt()

  /// Whether an answer for `attempt` is still wanted.
  func isAwaiting(_ attempt: DraftAttempt) -> Bool {
    state == .analysing && attempt == self.attempt
  }

  mutating func answer(_ answer: DraftState<Proposal, Reason>, for attempt: DraftAttempt) {
    guard isAwaiting(attempt) else { return }
    state = answer
  }

  /// The read ended with an error. A cancelled one says nothing of the picture, so the draft
  /// stays as it is for the read to be started again.
  mutating func failed(_ error: any Error, for attempt: DraftAttempt, because reason: Reason) {
    guard !(error is CancellationError) else { return }
    answer(.unavailable(reason), for: attempt)
  }

  /// What was proposed is no longer there to check.
  mutating func withdraw(because reason: Reason) {
    guard case .proposed = state else { return }
    state = .unavailable(reason)
  }

  mutating func retake() {
    guard case .unavailable = state else { return }
    attempt = DraftAttempt()
    state = .analysing
  }

  /// Cancelled, or left to type the food instead.
  mutating func discard() {
    guard state != .given else { return }
    state = .discarded
  }

  /// An edit that throws changes nothing.
  mutating func change<Failure: Error>(
    _ edit: (inout Proposal) throws(Failure) -> Void
  ) throws(Failure) {
    guard case .proposed(var proposal) = state else { return }
    try edit(&proposal)
    state = .proposed(proposal)
  }

  mutating func give() {
    guard case .proposed = state else { return }
    state = .given
  }
}
