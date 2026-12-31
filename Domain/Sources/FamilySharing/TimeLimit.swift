/// A call that took longer than it may.
public struct TimedOut: Error, Equatable {
  public init() {}
}

/// Makes a slow call end by a limit, so that no screen is left waiting on it.
public struct TimeLimit: Sendable {
  private let limit: Duration
  private let sleep: @Sendable (Duration) async throws -> Void

  public init(
    _ limit: Duration,
    sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
  ) {
    self.limit = limit
    self.sleep = sleep
  }

  /// What `work` gives, or `TimedOut`. Cancelling the caller ends the call with
  /// `CancellationError`. Either way the work is cancelled, and it is not waited for: a task group
  /// would wait, and work that ignores cancellation would then hold the call past its limit.
  public func run<Value: Sendable>(
    _ work: @escaping @Sendable () async throws -> Value
  ) async throws -> Value {
    try Task.checkCancellation()
    let (ends, end) = AsyncStream.makeStream(of: Result<Value, any Error>.self)
    let working = Task {
      do { end.yield(.success(try await work())) } catch { end.yield(.failure(error)) }
    }
    let timing = Task { [limit, sleep] in
      // A wait that fails ends the call too, so that nothing can leave it without a limit.
      try? await sleep(limit)
      end.yield(.failure(TimedOut()))
    }
    defer {
      working.cancel()
      timing.cancel()
    }
    // The stream stops with nothing when the caller is cancelled.
    for await first in ends { return try first.get() }
    throw CancellationError()
  }
}
