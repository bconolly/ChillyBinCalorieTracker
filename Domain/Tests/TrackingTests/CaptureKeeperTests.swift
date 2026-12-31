import FamilySharing
import Foundation
import TestSupport
import Testing
import Tracking

private let picture = Data([1, 2, 3])

/// Waits for what another task is about to do. A test that never gets there is ended by its limit.
@MainActor private func wait(until holds: () async -> Bool) async {
  while await !holds() { await Task.yield() }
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
