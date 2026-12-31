import FamilySharing
import Synchronization
import TestSupport
import Testing

/// Work that goes on until it is let go, and how much of it has run at once.
private actor Work {
  private(set) var started = 0
  private(set) var running = 0
  private(set) var most = 0
  private var held: [CheckedContinuation<Void, Never>] = []

  func hold() async {
    started += 1
    running += 1
    most = max(most, running)
    await withCheckedContinuation { held.append($0) }
    running -= 1
  }

  func release() {
    if !held.isEmpty { held.removeFirst().resume() }
  }
}

private func wait(until holds: () async -> Bool) async {
  while await !holds() { await Task.yield() }
}

@Suite(.timeLimit(.minutes(1))) struct OneAtATimeTests {
  @Test func theNextWaitsUntilTheLastHasEnded() async throws {
    let (turn, work) = (OneAtATime(), Work())
    let first = Task { try await turn.run { await work.hold() } }
    await wait { await work.started == 1 }
    let second = Task { try await turn.run { await work.hold() } }
    for _ in 0..<100 { await Task.yield() }
    #expect(await work.started == 1)
    await work.release()
    await wait { await work.started == 2 }
    await work.release()
    try await first.value
    try await second.value
    #expect(await work.most == 1)
  }

  /// A call that has timed out goes on working, and so goes on holding the turn.
  @Test func aCallThatTimesOutKeepsTheTurnUntilItsWorkEnds() async throws {
    let (turn, work) = (OneAtATime(), Work())
    let limit = TimeLimit(.zero, sleep: { _ in await wait { await work.started == 1 } })
    await #expect(throws: TimedOut.self) {
      try await limit.run { try await turn.run { await work.hold() } }
    }
    let next = Task { try await turn.run { await work.hold() } }
    for _ in 0..<100 { await Task.yield() }
    #expect(await work.started == 1)
    await work.release()
    await wait { await work.started == 2 }
    await work.release()
    try await next.value
  }

  @Test func aCallerCancelledWhileWaitingLeavesAndRunsNothing() async throws {
    let (turn, work) = (OneAtATime(), Work())
    let first = Task { try await turn.run { await work.hold() } }
    await wait { await work.started == 1 }
    let second = Task { try await turn.run { await work.hold() } }
    for _ in 0..<100 { await Task.yield() }
    second.cancel()
    await #expect(throws: CancellationError.self) { try await second.value }
    await work.release()
    try await first.value
    let third = Task { try await turn.run { await work.hold() } }
    await wait { await work.started == 2 }
    await work.release()
    try await third.value
  }

  @Test func thoseWaitingGoInTheOrderTheyCame() async throws {
    let (turn, work) = (OneAtATime(), Work())
    let (order, record) = AsyncStream.makeStream(of: Int.self)
    func call(_ number: Int) -> Task<Void, any Error> {
      Task {
        try await turn.run {
          record.yield(number)
          await work.hold()
        }
      }
    }
    let first = call(1)
    await wait { await work.started == 1 }
    let second = call(2)
    await wait { await turn.waitingCount == 1 }
    let third = call(3)
    await wait { await turn.waitingCount == 2 }
    for started in 1...3 {
      await wait { await work.started == started }
      await work.release()
    }
    for task in [first, second, third] { try await task.value }
    record.finish()
    var went: [Int] = []
    for await number in order { went.append(number) }
    #expect(went == [1, 2, 3])
  }

  /// Cancelled after the turn is handed to it and before it can run.
  @Test func aCallerCancelledAsItIsHandedTheTurnRunsNothingAndPassesItOn() async throws {
    let waiter = Mutex<Task<Void, any Error>?>(nil)
    let turn = OneAtATime(handedOn: { waiter.withLock { $0?.cancel() } })
    let work = Work()
    let first = Task { try await turn.run { await work.hold() } }
    await wait { await work.started == 1 }
    // Ends at once if it runs, so that running it fails the test rather than holding it.
    let second = Task { try await turn.run { _ = Issue.record("a cancelled caller ran") } }
    waiter.withLock { $0 = second }
    await wait { await turn.waitingCount == 1 }
    await work.release()
    try await first.value
    await #expect(throws: CancellationError.self) { try await second.value }
    #expect(try await turn.run { true })
  }

  @Test func workThatFailsGivesUpTheTurn() async throws {
    struct Failure: Error {}
    let turn = OneAtATime()
    await #expect(throws: Failure.self) { try await turn.run { throw Failure() } }
    #expect(try await turn.run { 1 } == 1)
  }

  @Test func neverRunsTwoAtOnceHoweverCallsAreCancelled() async {
    let holds = await checkAsyncProperty(cases: 200) { random in
      let (turn, work) = (OneAtATime(), Work())
      var calls: [Task<Void, any Error>] = []
      for _ in 0..<8 {
        switch Int.random(in: 0..<3, using: &random) {
        case 0: calls.append(Task { try await turn.run { await work.hold() } })
        case 1: calls.randomElement(using: &random)?.cancel()
        default: await work.release()
        }
        if Bool.random(using: &random) { await Task.yield() }
      }
      let ending = Task {
        while !Task.isCancelled {
          await work.release()
          await Task.yield()
        }
      }
      for call in calls { _ = await call.result }
      ending.cancel()
      // Free again, however the calls ended.
      let after = (try? await turn.run { true }) ?? false
      return await work.most <= 1 && after
    }
    #expect(holds)
  }
}
