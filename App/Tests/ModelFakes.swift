import CoreGraphics
import FamilySharing
import Foundation
import Testing
import Tracking
import os

/// Says when it has started and when it was told to stop, and never answers by itself.
struct SlowModel: Sendable {
  let started = AsyncStream.makeStream(of: Void.self)
  let stopped = AsyncStream.makeStream(of: Void.self)

  func ask<Answer>(_ image: CGImage) async throws -> Answer {
    started.continuation.yield()
    do { try await Task.sleep(for: .seconds(600)) } catch {
      stopped.continuation.yield()
      throw error
    }
    throw OtherError()
  }

  /// Cancels `call` once the model is asked, and waits for the model to be told to stop.
  func isStoppedByCancelling<Answer: Sendable>(
    _ call: @escaping @Sendable () async throws -> Answer
  ) async {
    let asking = Task { try await call() }
    var starts = started.stream.makeAsyncIterator()
    _ = await starts.next()
    asking.cancel()
    await #expect(throws: CancellationError.self) { try await asking.value }
    var stops = stopped.stream.makeAsyncIterator()
    _ = await stops.next()
  }
}

/// How many were being asked at once, at most.
struct AskedAtOnce: Sendable {
  private let asked = OSAllocatedUnfairLock(initialState: (now: 0, most: 0))

  var most: Int { asked.withLock { $0.most } }

  /// Gives `answer` after long enough for another to be asked beside it.
  func answering<Answer: Sendable>(_ answer: Answer) async throws -> Answer {
    asked.withLock {
      $0.now += 1
      $0.most = max($0.most, $0.now)
    }
    try await Task.sleep(for: .milliseconds(50))
    asked.withLock { $0.now -= 1 }
    return answer
  }
}

/// For a call to the phone's own model. A simulator may say it has the model and still not run it,
/// so any of the port's errors will do.
func endsAsAPortAllows<Answer: Sendable>(_ call: () async throws -> Answer) async throws {
  do {
    _ = try await call()
  } catch is TimedOut {
  } catch is RecogniserUnavailable {
  } catch is UnreadablePicture {
  }
}

/// Keeps what a model was given.
struct Given<Value: Sendable>: Sendable {
  private let kept = OSAllocatedUnfairLock<Value?>(initialState: nil)

  var value: Value? { kept.withLock { $0 } }

  func keep(_ value: Value) {
    kept.withLock { $0 = value }
  }
}

struct OtherError: Error {}
