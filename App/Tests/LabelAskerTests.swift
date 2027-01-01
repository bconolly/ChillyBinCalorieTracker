import FamilySharing
import Testing
import Tracking
import UIKit

@testable import ChillyBin

/// Where the red patch of `marked` is, in fractions of it the way up it was taken.
private let patch = LabelPiece("Energy", left: 0.1, top: 0.65, width: 0.2, height: 0.2)
private let markedSize = CGSize(width: 3000, height: 2000)

/// White, with a red patch low on the left.
private func marked() -> UIImage {
  VisionLabelReaderTests.renderer(markedSize).image { context in
    UIColor.white.setFill()
    context.fill(CGRect(origin: .zero, size: markedSize))
    UIColor.red.setFill()
    context.fill(
      CGRect(
        x: patch.left * markedSize.width, y: patch.top * markedSize.height,
        width: patch.width * markedSize.width, height: patch.height * markedSize.height))
  }
}

private func photo() throws -> Data {
  try #require(marked().pngData())
}

private let printed = LabelAnswer(
  showsEnergy: true, firstColumn: "Per serve", secondColumn: "Per 100 g", servingSize: "40 g",
  energyPerServing: "600 kJ", energyPer100: "1500 kJ")

private func asker(
  limit: Duration = .seconds(60), canBeAsked: Bool = true, ask: @escaping OnDeviceLabelAsker.Ask
) -> OnDeviceLabelAsker {
  OnDeviceLabelAsker(
    call: ModelCall(limit: limit, turn: OneAtATime(), canBeAsked: { canBeAsked }), ask: ask)
}

private func answer(
  _ model: OnDeviceLabelAsker, for picture: Data? = nil, within crop: LabelCrop = .whole
) async throws -> LabelAnswer {
  try await model.answer(for: picture ?? photo(), within: crop)
}

/// Whether the pixel at this point of the picture, in fractions of it, is red.
private func isRed(_ image: CGImage, across: Double, down: Double) -> Bool {
  let point = CGRect(
    x: Int(Double(image.width) * across), y: Int(Double(image.height) * down), width: 1,
    height: 1)
  var pixel = [UInt8](repeating: 0, count: 4)
  pixel.withUnsafeMutableBytes { bytes in
    let context = CGContext(
      data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    if let part = image.cropping(to: point) {
      context?.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
  }
  return pixel[0] > 180 && pixel[1] < 90 && pixel[2] < 90
}

struct LabelAskerTests {
  @Test func givesTheModelsAnswer() async throws {
    let read = try await answer(asker { _ in printed })
    #expect(read.showsEnergy)
    #expect(read.firstColumn == "Per serve" && read.secondColumn == "Per 100 g")
    #expect(read.servingSize == "40 g")
    #expect(read.energyPerServing == "600 kJ" && read.energyPer100 == "1500 kJ")
  }

  @Test func asksNothingOfAModelThatCannotBeAsked() async {
    let model = asker(canBeAsked: false) { _ in
      Issue.record("The model was asked")
      return printed
    }
    await #expect(throws: RecogniserUnavailable.self) { try await answer(model) }
  }

  @Test(arguments: [Data(), Data("not a picture".utf8)])
  func refusesWhatIsNotAPicture(data: Data) async {
    let model = asker { _ in printed }
    await #expect(throws: UnreadablePicture.self) { try await answer(model, for: data) }
  }

  @Test func saysTheModelIsNotAvailable() async {
    let model = asker { _ in throw ModelFailure.cannotBeAsked }
    await #expect(throws: RecogniserUnavailable.self) { try await answer(model) }
  }

  @Test func saysTheModelTookTooLong() async {
    let model = asker { _ in throw ModelFailure.tookTooLong }
    await #expect(throws: TimedOut.self) { try await answer(model) }
  }

  @Test(arguments: [
    ModelFailure.declined as any Error, OtherError(), CancellationError(),
  ])
  func givesNothingWhereTheModelGivesNoAnswer(error: any Error) async throws {
    let read = try await answer(asker { _ in throw error })
    #expect(!read.showsEnergy)
    #expect(read.energyPerServing.isEmpty && read.energyPer100.isEmpty)
  }

  @Test func givesUpAtItsTimeLimit() async {
    let model = asker(limit: .milliseconds(200)) { try await SlowModel().ask($0) }
    await #expect(throws: TimedOut.self) { try await answer(model) }
  }

  @Test func stopsTheModelWhenCancelled() async throws {
    let slow = SlowModel()
    let model = asker { try await slow.ask($0) }
    let picture = try photo()
    await slow.isStoppedByCancelling { try await model.answer(for: picture, within: .whole) }
  }

  /// Stored upright, and on its side as a camera held upright stores it. The part is kept at the
  /// size it was read, which is more than a photo of a meal is given at.
  @Test(arguments: [false, true])
  func givesTheModelOnlyThePanelTheRightWayUp(onItsSide: Bool) async throws {
    let sideways = VisionLabelReaderTests.onItsSide(marked())
    let picture =
      try onItsSide
      ? VisionLabelReaderTests.jpeg(sideways, orientation: .right) : photo()
    let given = Given<CGImage>()
    let model = asker { image in
      given.keep(image)
      return printed
    }
    let crop = LabelCrop([patch])
    _ = try await answer(model, for: picture, within: crop)
    let panel = try #require(given.value)
    #expect(abs(Double(panel.width) - crop.width * markedSize.width) <= 2)
    #expect(abs(Double(panel.height) - crop.height * markedSize.height) <= 2)
    // The patch is in the middle of its own crop, with the white round it.
    #expect(isRed(panel, across: 0.5, down: 0.5))
    #expect(!isRed(panel, across: 0.01, down: 0.01))
  }

  /// No turn is given to either, so each takes the app's own.
  @Test func aLabelAndAMealAreAskedOneAtATime() async throws {
    let asked = AskedAtOnce()
    let label = OnDeviceLabelAsker(call: ModelCall(limit: .seconds(60), canBeAsked: { true })) {
      _ in try await asked.answering(printed)
    }
    let meal = OnDeviceFoodRecogniser(call: ModelCall(limit: .seconds(60), canBeAsked: { true })) {
      _ in try await asked.answering([SeenFood]())
    }
    let picture = try photo()
    async let first = label.answer(for: picture, within: .whole)
    async let second = meal.foods(in: picture)
    _ = try await (first, second)
    #expect(asked.most == 1)
  }

  /// Each field is given something of its own, so that no two can be swapped unnoticed.
  @Test func keepsEachFieldOfTheModelsAnswer() {
    let answer = LabelAnswer(
      OnDeviceLabelAsker.Label(
        showsEnergy: true, firstColumn: "first", secondColumn: "second", servingSize: "serving",
        energyPerServing: "per serving", energyPer100: "per 100"))
    #expect(answer.showsEnergy)
    #expect(answer.firstColumn == "first")
    #expect(answer.secondColumn == "second")
    #expect(answer.servingSize == "serving")
    #expect(answer.energyPerServing == "per serving")
    #expect(answer.energyPer100 == "per 100")
  }

  /// A simulator may say it has the model and still not run it, so any of the port's errors will
  /// do. The limit is the app's own.
  @Test(.enabled(if: OnDeviceModel.isReady()), .timeLimit(.minutes(1)))
  func theRealModelEnds() async throws {
    let picture = try photo()
    do {
      _ = try await OnDeviceLabelAsker().answer(for: picture, within: .whole)
    } catch is TimedOut {
    } catch is RecogniserUnavailable {
    } catch is UnreadablePicture {
    }
  }
}
