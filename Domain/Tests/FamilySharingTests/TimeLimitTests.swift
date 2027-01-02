import TestSupport
import Testing

@testable import FamilySharing

/// Holds up whoever waits, deaf to cancellation, until it is opened.
private actor Gate {
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private var isOpen = false

  func wait() async {
    if !isOpen { await withCheckedContinuation { waiting.append($0) } }
  }

  func open() {
    isOpen = true
    for continuation in waiting { continuation.resume() }
    waiting = []
  }
}

private struct Broken: Error {}

/// A limit that never passes.
private let patient = TimeLimit(.seconds(3600))
/// A limit that has passed as soon as it is waited for.
private let spent = TimeLimit(.seconds(5)) { _ in }

/// Should a call fail to end, the suite fails and does not hang.
@Suite(.timeLimit(.minutes(1)))
struct TimeLimitTests {
  @Test func givesWhatTheWorkGivesInTime() async throws {
    #expect(try await patient.run { 7 } == 7)
    await #expect(throws: Broken.self) { try await patient.run { throw Broken() } }
  }

  @Test func waitsForItsOwnLimit() async {
    let limit = TimeLimit(.seconds(5)) { asked in #expect(asked == .seconds(5)) }
    let gate = Gate()
    await #expect(throws: TimedOut.self) { try await limit.run { await gate.wait() } }
    await gate.open()
  }

  @Test func tellsLateWorkToStop() async {
    let (stopped, stop) = AsyncStream.makeStream(of: Void.self)
    await #expect(throws: TimedOut.self) {
      try await spent.run {
        await withTaskCancellationHandler {
          for await _ in AsyncStream<Void>.makeStream().stream {}
        } onCancel: {
          stop.yield()
        }
      }
    }
    var signals = stopped.makeAsyncIterator()
    #expect(await signals.next() != nil)
  }

  @Test func passesOnCancellation() async {
    let gate = Gate()
    let (started, start) = AsyncStream.makeStream(of: Void.self)
    let call = Task {
      try await patient.run {
        start.yield()
        await gate.wait()
      }
    }
    var signals = started.makeAsyncIterator()
    _ = await signals.next()
    call.cancel()
    await #expect(throws: CancellationError.self) { try await call.value }
    await gate.open()
  }

  @Test func doesNotStartWorkForACallerAlreadyCancelled() async {
    let call = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      try await patient.run { () -> Void in Issue.record("The work ran.") }
    }
    await #expect(throws: CancellationError.self) { try await call.value }
  }

  @Test func allowsTheFurtherTimeOnceTheWorkHasReachedThere() async throws {
    let (asked, ask) = AsyncStream.makeStream(of: Duration.self)
    let first = Gate()
    let limit = TimeLimit(.seconds(5)) { time in
      ask.yield(time)
      // Only the first wait ends, and only when the test says.
      if time == .seconds(5) {
        await first.wait()
      } else {
        try await Task.sleep(for: .seconds(600))
      }
    }
    let end = Gate()
    let call = Task {
      try await limit.run(thenAllowing: .seconds(7)) { reached in
        reached()
        reached()
        await end.wait()
        return 7
      }
    }
    var times = asked.makeAsyncIterator()
    let waits = [await times.next(), await times.next()]
    #expect(Set(waits) == [.seconds(5), .seconds(7)])
    await first.open()
    try await Task.sleep(for: .milliseconds(50))
    await end.open()
    #expect(try await call.value == 7)
    ask.finish()
    #expect(await times.next() == nil)
  }

  @Test func theFurtherTimeEndsTheCallToo() async {
    let limit = TimeLimit(.seconds(3600)) { time in
      if time != .zero { try await Task.sleep(for: time) }
    }
    let gate = Gate()
    await #expect(throws: TimedOut.self) {
      try await limit.run(thenAllowing: .zero) { reached in
        reached()
        await gate.wait()
      }
    }
    await gate.open()
  }

  /// Real waits of a few milliseconds at most, against work that only ends once the call has.
  @Test func everyCallEndsByItsTimeLimit() async {
    let holds = await checkAsyncProperty(cases: 500) { random in
      let limit = TimeLimit(.microseconds(Int.random(in: -1000...2000, using: &random)))
      let gate = Gate()
      do {
        try await limit.run { await gate.wait() }
        return false
      } catch {
        await gate.open()
        return error is TimedOut
      }
    }
    #expect(holds)
  }
}
