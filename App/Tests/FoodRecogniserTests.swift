import FamilySharing
import Foundation
import Testing
import Tracking
import UIKit

@testable import ChillyBin

/// A plate of something round and something green.
func plate() throws -> Data {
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
    call: ModelCall(limit: limit, turn: OneAtATime(), canBeAsked: { canBeAsked }), ask: ask)
}

struct FoodRecogniserTests {
  @Test func givesTheModelsAnswer() async throws {
    let model = recogniser { _ in rice }
    #expect(try await model.foods(in: plate()) == rice)
  }

  @Test(arguments: [(true, ["green curry", "rice"]), (false, [])] as [(Bool, [String])])
  func listsADishByTheMenuNameTheModelGaveIt(shows: Bool, names: [String]) {
    let answer = FoodPhotoAnswer(
      scene: "a bowl on a table", showsFoodOrDrink: shows, menuName: "green curry",
      foods: [
        FoodPhotoAnswer.Food(name: "curry", count: 1),
        FoodPhotoAnswer.Food(name: "rice", count: 1),
      ])
    #expect(answer.listed.map(\.name) == names)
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

  /// So that the screen is not left analysing.
  @Test func findsNoFoodAfterACancellationNobodyAskedFor() async throws {
    let model = recogniser { _ in throw CancellationError() }
    #expect(try await model.foods(in: plate()) == [])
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
    let given = Given<(width: Int, height: Int)>()
    let model = recogniser { image in
      given.keep((image.width, image.height))
      return rice
    }
    _ = try await model.foods(in: photo)
    let (width, height) = try #require(given.value)
    #expect(height == longest)
    // Turned the right way up.
    #expect(width > 0 && width < height)
  }

  @Test func countsTheWaitForItsTurnInItsTimeLimit() async throws {
    let turn = OneAtATime()
    let slow = SlowModel()
    let picture = try plate()
    let first = OnDeviceFoodRecogniser(
      call: ModelCall(limit: .seconds(600), turn: turn, canBeAsked: { true }),
      ask: { try await slow.ask($0) })
    let holding = Task { try await first.foods(in: picture) }
    var started = slow.started.stream.makeAsyncIterator()
    _ = await started.next()
    let outOfTurn: OnDeviceFoodRecogniser.Ask = { _ in
      Issue.record("The model was asked out of turn")
      return rice
    }
    let second = OnDeviceFoodRecogniser(
      call: ModelCall(limit: .milliseconds(200), turn: turn, canBeAsked: { true }), ask: outOfTurn)
    await #expect(throws: TimedOut.self) { try await second.foods(in: picture) }
    holding.cancel()
    await #expect(throws: CancellationError.self) { try await holding.value }
  }

  @Test func givesUpAtItsTimeLimit() async {
    let model = recogniser(limit: .milliseconds(200), ask: { try await SlowModel().ask($0) })
    await #expect(throws: TimedOut.self) { try await model.foods(in: plate()) }
  }

  @Test func stopsTheModelWhenCancelled() async throws {
    let slow = SlowModel()
    let model = recogniser { try await slow.ask($0) }
    let picture = try plate()
    await slow.isStoppedByCancelling { try await model.foods(in: picture) }
  }

  /// No turn is given to either, so each takes the app's own.
  @Test func twoRecognisersAskOneAtATime() async throws {
    let asked = AskedAtOnce()
    let ask: OnDeviceFoodRecogniser.Ask = { _ in try await asked.answering(rice) }
    let picture = try plate()
    let one = OnDeviceFoodRecogniser(
      call: ModelCall(limit: .seconds(60), canBeAsked: { true }), ask: ask)
    let other = OnDeviceFoodRecogniser(
      call: ModelCall(limit: .seconds(60), canBeAsked: { true }), ask: ask)
    async let first = one.foods(in: picture)
    async let second = other.foods(in: picture)
    _ = try await (first, second)
    #expect(asked.most == 1)
  }

  /// The limit is the app's own.
  @Test(.enabled(if: OnDeviceModel.isReady()), .timeLimit(.minutes(1)))
  func theRealModelEnds() async throws {
    let picture = try plate()
    try await endsAsAPortAllows {
      try await OnDeviceFoodRecogniser().foods(in: picture)
    }
  }
}
