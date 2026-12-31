import Foundation

/// Lets one piece of work run at a time, and the rest wait their turn. The turn is held until the
/// work itself ends, so that work which a `TimeLimit` has given up on still holds it.
public actor OneAtATime {
  private var isTaken = false
  private var waiting: [(id: UUID, turn: CheckedContinuation<Void, any Error>)] = []

  private let handedOn: @Sendable () -> Void

  /// `handedOn` is called once the turn is given to a caller who was waiting and before that
  /// caller can run, so that a test can cancel there.
  public init(handedOn: @escaping @Sendable () -> Void = {}) {
    self.handedOn = handedOn
  }

  /// How many callers are waiting for the turn.
  public var waitingCount: Int { waiting.count }

  /// Waits for the turn, then runs `work`. A caller cancelled while it waits leaves with
  /// `CancellationError`, and lets go of what `work` holds.
  public func run<Value: Sendable>(
    _ work: @Sendable () async throws -> Value
  ) async throws -> Value {
    try await take()
    defer { pass() }
    // The turn may have been handed over as the caller was cancelled.
    try Task.checkCancellation()
    return try await work()
  }

  private func take() async throws {
    try Task.checkCancellation()
    guard isTaken else {
      isTaken = true
      return
    }
    let id = UUID()
    // Asked to leave only once it is waiting, as that too has to run here.
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { waiting.append((id, $0)) }
    } onCancel: {
      Task { await self.leave(id) }
    }
  }

  private func leave(_ id: UUID) {
    guard let place = waiting.firstIndex(where: { $0.id == id }) else { return }
    waiting.remove(at: place).turn.resume(throwing: CancellationError())
  }

  private func pass() {
    if waiting.isEmpty {
      isTaken = false
    } else {
      waiting.removeFirst().turn.resume()
      handedOn()
    }
  }
}
