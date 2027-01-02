import FamilySharing
import Foundation
import Synchronization
import TestSupport
import Testing
import Tracking

private let picture = Data([1, 2, 3])

/// Waits for what another task is about to do. A test that never gets there is ended by its limit.
@MainActor private func wait(until holds: () async -> Bool) async {
  while await !holds() { await Task.yield() }
}

/// Lets what has been sent to the main actor run.
@MainActor private func settle() async {
  for _ in 0..<20 { await Task.yield() }
}

/// A keeper that has been told `state`, and the task that goes on listening.
@MainActor private func watched(
  _ source: ScriptedPhotoSource, _ state: CameraState = .ready,
  limit: TimeLimit = TimeLimit(.seconds(600))
) async -> (CaptureKeeper, Task<Void, Never>) {
  let keeper = CaptureKeeper(source: source, limit: limit)
  let watching = Task { await keeper.watch() }
  source.camera.yield(state)
  await wait { keeper.phase != .starting }
  return (keeper, watching)
}

/// The test clock: one alarm for the wait for the shot, and one for the wait for its file.
private struct Alarms {
  let shot = Gate<Void>()
  let file = Gate<Void>()

  var limit: TimeLimit {
    TimeLimit(Rules.photoTakingLimit) { [shot, file] time in
      try await (time == Rules.photoTakingLimit ? shot : file).wait()
    }
  }

  func close() async {
    await shot.close()
    await file.close()
  }
}

/// A keeper with a photo on its way, once it is waiting for the shot.
@MainActor private func waitingForTheShot() async throws -> (
  ScriptedPhotoSource, Alarms, CaptureKeeper, Task<Void, Never>, take: Task<Void, Never>
) {
  let source = ScriptedPhotoSource([.held])
  let alarms = Alarms()
  let (keeper, watching) = await watched(source, limit: alarms.limit)
  let take = Task { await keeper.take() }
  try await alarms.shot.reached()
  return (source, alarms, keeper, watching, take)
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct CaptureKeeperTests {
  @Test func nothingIsKnownOfTheCameraUntilItSays() {
    #expect(CaptureKeeper(source: ScriptedPhotoSource()).phase == .starting)
  }

  @Test(arguments: [
    (CameraState.ready, CaptureKeeper.Phase.ready), (.refused, .refused),
    (.unavailable, .unavailable),
  ])
  func showsWhatTheCameraSays(state: CameraState, phase: CaptureKeeper.Phase) async {
    let (keeper, watching) = await watched(ScriptedPhotoSource(), state)
    defer { watching.cancel() }
    #expect(keeper.phase == phase)
  }

  @Test(arguments: [CameraState.refused, .unavailable])
  func noPhotoIsAskedForWithoutACamera(state: CameraState) async {
    let source = ScriptedPhotoSource([.picture(picture)])
    let (keeper, watching) = await watched(source, state)
    defer { watching.cancel() }
    await keeper.take()
    #expect(await source.photos == 0)
    #expect(keeper.phase == state.phase)
  }

  @Test func aPhotoIsTaken() async {
    let source = ScriptedPhotoSource([.picture(picture)])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    await keeper.take()
    #expect(keeper.phase == .taken(picture))
    #expect(!keeper.needsCamera)
    #expect(!keeper.failed)
  }

  @Test func aSecondTapWhileTakingAsksForNoSecondPhoto() async {
    let source = ScriptedPhotoSource([.held, .picture(picture)])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    let first = Task { await keeper.take() }
    await wait { await source.photos == 1 }
    #expect(keeper.phase == .taking)
    #expect(keeper.needsCamera)
    await keeper.take()
    await source.release(picture)
    await first.value
    #expect(await source.photos == 1)
    #expect(keeper.phase == .taken(picture))
  }

  /// The owner waited about ten seconds on the camera, with nothing said, for the file of a shot
  /// already captured.
  @Test func theScreenMovesOnOnceTheShotIsCaptured() async {
    let source = ScriptedPhotoSource([.held])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    let take = Task { await keeper.take() }
    await wait { await source.photos == 1 }
    await source.capture()
    // A bounded wait, so that a screen that never moves on fails here and does not hang.
    for _ in 0..<1000 where keeper.phase == .taking { await Task.yield() }
    #expect(keeper.phase == .finishing)
    #expect(keeper.needsCamera)
    await source.release(picture)
    await take.value
    #expect(keeper.phase == .taken(picture))
  }

  @Test(arguments: [false, true])
  func aCapturedShotThatGivesNoPhotoGoesBackToTheCamera(isTimedOut: Bool) async {
    let source = ScriptedPhotoSource([.held])
    let alarms = Alarms()
    let (keeper, watching) = await watched(source, limit: alarms.limit)
    defer { watching.cancel() }
    let take = Task { await keeper.take() }
    await wait { await source.photos == 1 }
    await source.capture()
    await wait { keeper.phase == .finishing }
    if isTimedOut {
      await wait { await alarms.file.waits == 1 }
      await alarms.file.answer(.success(()))
    } else {
      await source.fail()
    }
    await take.value
    #expect(keeper.phase == .ready)
    #expect(keeper.failed)
    // Said again, and late.
    await source.capture()
    await settle()
    #expect(keeper.phase == .ready)
    await source.fail()
    await alarms.close()
  }

  @Test func aShotThatIsNotCapturedIsGivenUpOnAtTheFirstLimit() async throws {
    let (source, alarms, keeper, watching, take) = try await waitingForTheShot()
    defer { watching.cancel() }
    await alarms.shot.answer(.success(()))
    await take.value
    #expect(keeper.phase == .ready)
    #expect(keeper.failed)
    #expect(await alarms.file.waits == 0)
    await source.release(picture)
    await settle()
    #expect(keeper.phase == .ready)
    await alarms.close()
  }

  /// A file that is slow to finish is not thrown away with the photo already taken.
  @Test func aCapturedShotIsWaitedForPastTheFirstLimit() async throws {
    let (source, alarms, keeper, watching, take) = try await waitingForTheShot()
    defer { watching.cancel() }
    await source.capture()
    try await alarms.file.reached()
    await alarms.shot.answer(.success(()))
    // Time for a keeper that gave up here to show it.
    try await Task.sleep(for: .milliseconds(50))
    #expect(keeper.phase == .finishing)
    await source.release(picture)
    await take.value
    #expect(keeper.phase == .taken(picture))
    await alarms.close()
  }

  @Test func theShotIsAllowedTenSecondsAndThenItsFileTwentyMore() async {
    let asked = Mutex<[Duration]>([])
    let limit = TimeLimit(Rules.photoTakingLimit) { time in
      asked.withLock { $0.append(time) }
      try await Task.sleep(for: .seconds(600))
    }
    let source = ScriptedPhotoSource([.held])
    let (keeper, watching) = await watched(source, limit: limit)
    defer { watching.cancel() }
    let take = Task { await keeper.take() }
    await wait { await source.photos == 1 }
    await source.capture()
    await wait { asked.withLock { $0.count } == 2 }
    #expect(asked.withLock { $0 } == [.seconds(10), .seconds(20)])
    await source.release(picture)
    await take.value
  }

  @Test func theShotOfAnEarlierTryChangesNothing() async {
    let source = ScriptedPhotoSource([.failure, .held])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    await keeper.take()
    let take = Task { await keeper.take() }
    await wait { await source.photos == 2 }
    await source.capture(0)
    await settle()
    #expect(keeper.phase == .taking)
    await source.release(picture)
    await take.value
    keeper.retake()
    await source.capture()
    await settle()
    #expect(keeper.phase == .starting)
  }

  @Test func aShotIsSaidOnceAndNotAfterItIsGivenUpOn() {
    let said = Mutex(0)
    let signal = ShotSignal { said.withLock { $0 += 1 } }
    signal.captured()
    signal.captured()
    #expect(said.withLock { $0 } == 1)
    let late = ShotSignal { said.withLock { $0 += 1 } }
    late.giveUp()
    late.captured()
    #expect(said.withLock { $0 } == 1)
  }

  @Test func noPhotoIsSaidToBeFinishingWithNoneOnItsWay() async {
    let holds = await checkAsyncProperty(cases: 200) { random in
      let source = ScriptedPhotoSource(Array(repeating: .held, count: 12))
      let alarms = Alarms()
      let (keeper, watching) = await watched(source, limit: alarms.limit)
      defer { watching.cancel() }
      var take: Task<Void, Never>?
      var isCaptured = false
      var isRight = true
      for _ in 0..<12 where isRight {
        switch Int.random(in: 0..<7, using: &random) {
        case 0 where take == nil && keeper.phase == .ready:
          let before = await source.photos
          take = Task { await keeper.take() }
          await wait { await source.photos > before }
          isCaptured = false
        case 1:
          await source.capture()
          isCaptured = take != nil
        case 2:
          // Of an earlier try, where there is one.
          let photos = await source.photos
          if photos > 1 { await source.capture(Int.random(in: 0..<photos - 1, using: &random)) }
        case 3 where take != nil:
          if Bool.random(using: &random) {
            await source.release(picture)
          } else {
            await source.fail()
          }
          await take?.value
          take = nil
        case 4 where take != nil:
          let due = isCaptured ? alarms.file : alarms.shot
          while keeper.phase == .taking || keeper.phase == .finishing {
            await due.answer(.success(()))
            await Task.yield()
          }
          await take?.value
          take = nil
          await source.fail()
        case 5 where take == nil:
          keeper.retake()
          source.camera.yield(.ready)
          await wait { keeper.phase == .ready }
        case 6 where take != nil && isCaptured:
          // The first limit no longer counts.
          await alarms.shot.answer(.success(()))
        default: break
        }
        await settle()
        isRight = (keeper.phase == .finishing) == (take != nil && isCaptured)
      }
      await source.fail()
      await take?.value
      await alarms.close()
      return isRight
    }
    #expect(holds)
  }

  @Test func aPhotoThatFailsCanBeTakenAgain() async {
    let source = ScriptedPhotoSource([.failure, .picture(picture)])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    await keeper.take()
    #expect(keeper.phase == .ready)
    #expect(keeper.failed)
    await keeper.take()
    #expect(keeper.phase == .taken(picture))
    #expect(!keeper.failed)
  }

  @Test func aPhotoThatNeverComesEndsByTheLimit() async {
    let source = ScriptedPhotoSource([.held])
    let (keeper, watching) = await watched(source, limit: TimeLimit(.zero, sleep: { _ in }))
    defer { watching.cancel() }
    await keeper.take()
    #expect(keeper.phase == .ready)
    #expect(keeper.failed)
    await source.release(picture)
  }

  @Test func comingBackStartsFromNothing() async {
    let source = ScriptedPhotoSource()
    let (keeper, watching) = await watched(source)
    watching.cancel()
    await watching.value
    source.reopen()
    let again = Task { await keeper.watch() }
    defer { again.cancel() }
    await wait { keeper.phase == .starting }
    source.camera.yield(.unavailable)
    await wait { keeper.phase == .unavailable }
  }

  @Test func onceTakenTheCameraIsNotListenedToAgain() async {
    let source = ScriptedPhotoSource([.picture(picture)])
    let (keeper, watching) = await watched(source)
    await keeper.take()
    watching.cancel()
    await watching.value
    // Returns at once, as there is nothing to listen for.
    await keeper.watch()
    #expect(keeper.phase == .taken(picture))
  }

  @Test(arguments: [CameraState.unavailable, .refused])
  func theLastFailureIsForgottenOnceTheCameraStops(state: CameraState) async {
    let source = ScriptedPhotoSource([.failure])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    await keeper.take()
    source.camera.yield(state)
    await wait { keeper.phase == state.phase }
    #expect(!keeper.failed)
  }

  @Test func theLastFailureIsForgottenOnceTheCameraIsListenedToAgain() async {
    let source = ScriptedPhotoSource([.failure])
    let (keeper, watching) = await watched(source)
    await keeper.take()
    watching.cancel()
    await watching.value
    source.reopen()
    let again = Task { await keeper.watch() }
    defer { again.cancel() }
    await wait { !keeper.failed }
  }

  @Test func theBytesOfATakenPictureCanBeDroppedAndItStaysTaken() async {
    let source = ScriptedPhotoSource([.picture(picture)])
    let (keeper, watching) = await watched(source)
    defer { watching.cancel() }
    keeper.dropPicture()
    #expect(keeper.phase == .ready)
    await keeper.take()
    keeper.dropPicture()
    #expect(keeper.phase == .taken(Data()))
    #expect(!keeper.needsCamera)
  }

  @Test func retakingGoesBackToTheCamera() async {
    let source = ScriptedPhotoSource([.picture(picture), .picture(Data([4]))])
    let (keeper, watching) = await watched(source)
    await keeper.take()
    watching.cancel()
    await watching.value
    keeper.retake()
    // Nothing the camera said before still holds.
    #expect(keeper.phase == .starting)
    #expect(keeper.needsCamera)
    source.reopen()
    let again = Task { await keeper.watch() }
    defer { again.cancel() }
    source.camera.yield(.ready)
    await wait { keeper.phase == .ready }
    await keeper.take()
    #expect(keeper.phase == .taken(Data([4])))
  }

  @Test func onePictureAtMostHoweverTheTapsAndStatesFall() async {
    let holds = await checkAsyncProperty(cases: 100) { random in
      let answers = (0..<6).map { _ in
        Bool.random(using: &random) ? ScriptedPhotoSource.Answer.failure : .picture(picture)
      }
      let source = ScriptedPhotoSource(answers)
      let (keeper, watching) = await watched(source)
      defer { watching.cancel() }
      var taken = 0
      for _ in 0..<8 {
        if Bool.random(using: &random) {
          let before = await source.photos
          await keeper.take()
          if await source.photos > before, case .taken = keeper.phase { taken += 1 }
        } else {
          source.camera.yield([.ready, .refused, .unavailable].randomElement(using: &random)!)
          await Task.yield()
        }
      }
      return taken <= 1
    }
    #expect(holds)
  }
}

extension CameraState {
  fileprivate var phase: CaptureKeeper.Phase {
    switch self {
    case .ready: .ready
    case .refused: .refused
    case .unavailable: .unavailable
    }
  }
}
