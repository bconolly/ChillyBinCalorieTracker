import FamilySharing
import Foundation
import Testing
import Tracking
import UIKit
import os

@testable import ChillyBin

/// A plate of something round and something green.
private func plate() throws -> Data {
  let size = CGSize(width: 600, height: 600)
  let picture = VisionLabelReaderTests.renderer(size).image { context in
    UIColor.white.setFill()
    context.fill(CGRect(x: 0, y: 0, width: 600, height: 600))
    UIColor.brown.setFill()
    context.fill(CGRect(x: 120, y: 200, width: 200, height: 160))
    UIColor.green.setFill()
    context.fill(CGRect(x: 340, y: 220, width: 140, height: 140))
  }
  return try #require(picture.pngData())
}

private let rice = [SeenFood(name: "white rice", count: 1)]

private func recogniser(
  limit: Duration = .seconds(60), canBeAsked: Bool = true,
  ask: @escaping OnDeviceFoodRecogniser.Ask
) -> OnDeviceFoodRecogniser {
  OnDeviceFoodRecogniser(
    limit: limit, turn: OneAtATime(), canBeAsked: { canBeAsked }, ask: ask)
}

/// Says when it has started and when it was told to stop, and never answers by itself.
private struct SlowModel: Sendable {
  let started = AsyncStream.makeStream(of: Void.self)
  let stopped = AsyncStream.makeStream(of: Void.self)

  var ask: OnDeviceFoodRecogniser.Ask {
    { [start = started.continuation, stop = stopped.continuation] _ in
      start.yield()
      do { try await Task.sleep(for: .seconds(600)) } catch {
        stop.yield()
        throw error
      }
      return []
    }
  }
}

private struct OtherError: Error {}

struct FoodRecogniserTests {
  @Test func givesTheModelsAnswer() async throws {
    let model = recogniser { _ in rice }
    #expect(try await model.foods(in: plate()) == rice)
  }

  @Test func asksNothingOfAModelThatCannotBeAsked() async {
    let model = recogniser(canBeAsked: false) { _ in
      Issue.record("The model was asked")
      return rice
    }
    await #expect(throws: RecogniserUnavailable.self) { try await model.foods(in: plate()) }
  }

  @Test(arguments: [Data(), Data("not a picture".utf8)])
  func refusesWhatIsNotAPicture(data: Data) async {
    let model = recogniser { _ in rice }
    await #expect(throws: UnreadablePicture.self) { try await model.foods(in: data) }
  }

  @Test func saysTheModelIsNotAvailable() async {
    let model = recogniser { _ in throw ModelFailure.cannotBeAsked }
    await #expect(throws: RecogniserUnavailable.self) { try await model.foods(in: plate()) }
  }

  @Test func findsNoFoodWhereTheModelWillNotAnswer() async throws {
    let model = recogniser { _ in throw ModelFailure.declined }
    #expect(try await model.foods(in: plate()) == [])
  }

  @Test func saysTheModelTookTooLong() async {
    let model = recogniser { _ in throw ModelFailure.tookTooLong }
    await #expect(throws: TimedOut.self) { try await model.foods(in: plate()) }
  }

  /// Such as an answer that cannot be read, so that the screen offers a retake.
  @Test func findsNoFoodAfterAnyOtherError() async throws {
    let model = recogniser { _ in throw OtherError() }
    #expect(try await model.foods(in: plate()) == [])
  }

  @Test func passesOnAPictureTheModelCannotRead() async {
    let model = recogniser { _ in throw UnreadablePicture() }
    await #expect(throws: UnreadablePicture.self) { try await model.foods(in: plate()) }
  }

  /// Stored on its side, as a camera held upright stores it, and larger than the model is given.
  @Test func givesTheModelThePictureUprightAndNoLargerThanItsLimit() async throws {
    let longest = Rules.longestModelPictureSide
    let size = CGSize(width: longest + 1000, height: 800)
    let tall = VisionLabelReaderTests.renderer(size).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
    let photo = try VisionLabelReaderTests.jpeg(tall, orientation: .right)
    let given = OSAllocatedUnfairLock(initialState: (width: 0, height: 0))
    let model = recogniser { image in
      given.withLock { $0 = (image.width, image.height) }
      return rice
    }
    _ = try await model.foods(in: photo)
    let (width, height) = given.withLock { $0 }
    #expect(height == longest)
    // Turned the right way up.
    #expect(width > 0 && width < height)
  }

  @Test func countsTheWaitForItsTurnInItsTimeLimit() async throws {
    let turn = OneAtATime()
    let slow = SlowModel()
    let picture = try plate()
    let first = OnDeviceFoodRecogniser(
      limit: .seconds(600), turn: turn, canBeAsked: { true }, ask: slow.ask)
    let holding = Task { try await first.foods(in: picture) }
    var started = slow.started.stream.makeAsyncIterator()
    _ = await started.next()
    let outOfTurn: OnDeviceFoodRecogniser.Ask = { _ in
      Issue.record("The model was asked out of turn")
      return rice
    }
    let second = OnDeviceFoodRecogniser(
      limit: .milliseconds(200), turn: turn, canBeAsked: { true }, ask: outOfTurn)
    await #expect(throws: TimedOut.self) { try await second.foods(in: picture) }
    holding.cancel()
    await #expect(throws: CancellationError.self) { try await holding.value }
  }

  @Test func givesUpAtItsTimeLimit() async {
    let model = recogniser(limit: .milliseconds(200), ask: SlowModel().ask)
    await #expect(throws: TimedOut.self) { try await model.foods(in: plate()) }
  }

  @Test func stopsTheModelWhenCancelled() async throws {
    let slow = SlowModel()
    let model = recogniser(ask: slow.ask)
    let picture = try plate()
    let call = Task { try await model.foods(in: picture) }
    var started = slow.started.stream.makeAsyncIterator()
    _ = await started.next()
    call.cancel()
    await #expect(throws: CancellationError.self) { try await call.value }
    var stopped = slow.stopped.stream.makeAsyncIterator()
    _ = await stopped.next()
  }

  /// No turn is given, so these share the app's own.
  @Test func twoRecognisersAskOneAtATime() async throws {
    let asked = OSAllocatedUnfairLock(initialState: (now: 0, most: 0))
    let ask: OnDeviceFoodRecogniser.Ask = { _ in
      asked.withLock {
        $0.now += 1
        $0.most = max($0.most, $0.now)
      }
      try await Task.sleep(for: .milliseconds(50))
      asked.withLock { $0.now -= 1 }
      return rice
    }
    let picture = try plate()
    let one = OnDeviceFoodRecogniser(limit: .seconds(60), canBeAsked: { true }, ask: ask)
    let other = OnDeviceFoodRecogniser(limit: .seconds(60), canBeAsked: { true }, ask: ask)
    async let first = one.foods(in: picture)
    async let second = other.foods(in: picture)
    _ = try await (first, second)
    #expect(asked.withLock { $0.most } == 1)
  }

  /// A simulator may say it has the model and still not run it, so any of the port's errors will
  /// do. The limit is the app's own.
  @Test(.enabled(if: OnDeviceFoodRecogniser.isReady()), .timeLimit(.minutes(1)))
  func theRealModelEnds() async throws {
    let picture = try plate()
    do {
      _ = try await OnDeviceFoodRecogniser().foods(in: picture)
    } catch is TimedOut {
    } catch is RecogniserUnavailable {
    } catch is UnreadablePicture {
    }
  }
}
