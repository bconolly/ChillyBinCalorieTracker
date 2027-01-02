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
    // With nothing said to be reached, the further time never starts.
    try await run(thenAllowing: .zero) { _ in try await work() }
  }

  /// As `run`, for work that can say it has got somewhere. From when it first does, it has `more`,
  /// in place of what was left of the limit.
  public func run<Value: Sendable>(
    thenAllowing more: Duration,
    _ work: @escaping @Sendable (_ reached: @escaping @Sendable () -> Void) async throws -> Value
  ) async throws -> Value {
    try Task.checkCancellation()
    let (events, event) = AsyncStream.makeStream(of: Event<Value>.self)
    let working = Task {
      do {
        event.yield(.ended(.success(try await work { event.yield(.reached) })))
      } catch {
        event.yield(.ended(.failure(error)))
      }
    }
    func countdown(_ time: Duration, isFurther: Bool) -> Task<Void, Never> {
      Task { [sleep] in
        // A wait that fails ends the call too, so that nothing can leave it without a limit.
        try? await sleep(time)
        event.yield(.passed(isFurther: isFurther))
      }
    }
    var isFurther = false
    var timing = countdown(limit, isFurther: false)
    defer {
      working.cancel()
      timing.cancel()
    }
    // The stream stops with nothing when the caller is cancelled.
    for await next in events {
      switch next {
      case .ended(let result): return try result.get()
      case .reached where !isFurther:
        timing.cancel()
        isFurther = true
        timing = countdown(more, isFurther: true)
      // The first limit's passing says nothing once the further time has started.
      case .passed(isFurther): throw TimedOut()
      case .reached, .passed: break
      }
    }
    throw CancellationError()
  }

  private enum Event<Value: Sendable>: Sendable {
    case ended(Result<Value, any Error>)
    case reached
    case passed(isFurther: Bool)
  }
}
