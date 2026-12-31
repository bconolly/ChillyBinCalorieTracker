import FamilySharing
import Foundation
import TestSupport
import Testing
import Tracking

private let picture = Data([1, 2, 3])
private let seen = [SeenFood(name: "rice", count: 2), SeenFood(name: "unicorn", count: 1)]

private struct Failing: FoodRecogniser {
  let error: any Error & Sendable

  func foods(in picture: Data) throws -> [SeenFood] { throw error }
}

/// Answers only when it is told to.
private actor HeldRecogniser: FoodRecogniser {
  private(set) var asked = 0
  private var waiting: [CheckedContinuation<[SeenFood], Never>] = []

  func foods(in picture: Data) async -> [SeenFood] {
    asked += 1
    return await withCheckedContinuation { waiting.append($0) }
  }

  func answer(_ foods: [SeenFood]) {
    waiting.removeFirst().resume(returning: foods)
  }
}

@MainActor private func keeper(_ recogniser: any FoodRecogniser) -> PhotoKeeper {
  PhotoKeeper(recogniser: recogniser, library: FoodLibrary())
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct PhotoKeeperTests {
  @Test func matchesWhatIsSeenToTheTableOnce() async {
    let photo = keeper(ScriptedFoodRecogniser([seen]))
    #expect(photo.rows == nil)
    await photo.read(picture)
    #expect(photo.rows?.map(\.name) == ["Rice, white, cooked", "Unicorn"])
    #expect(photo.rows?.first?.portion?.shortAmountText == "2 cups")
    // Once proposed, nothing is asked again, so what was changed is kept.
    photo.draft.remove(photo.draft.rows[1].id)
    await photo.read(picture)
    #expect(photo.rows?.count == 1)
  }

  @Test(arguments: [
    (TimedOut() as any Error & Sendable, PhotoMeal.Reason.tookTooLong),
    (UnreadablePicture(), .unreadablePicture),
    (RecogniserUnavailable(), .notAvailable),
  ])
  func saysWhyAReadFailed(error: any Error & Sendable, reason: PhotoMeal.Reason) async {
    let photo = keeper(Failing(error: error))
    await photo.read(picture)
    #expect(photo.draft.state == .unavailable(reason))
  }

  @Test func isNotAvailableWithoutAFoodTable() async {
    let photo = PhotoKeeper(
      recogniser: ScriptedFoodRecogniser([seen]),
      library: FoodLibrary(table: { throw UnreadablePicture() }))
    await photo.read(picture)
    #expect(photo.draft.state == .unavailable(.notAvailable))
  }

  @Test func aPictureWithNoFoodCanBeTakenAgain() async {
    let photo = keeper(ScriptedFoodRecogniser([[], seen]))
    await photo.read(picture)
    #expect(photo.draft.state == .unavailable(.noFoodFound))
    photo.draft.retake()
    await photo.read(picture)
    #expect(photo.rows?.count == 2)
  }

  @Test func anAnswerForAnEarlierPictureChangesNothing() async {
    let recogniser = HeldRecogniser()
    let photo = keeper(recogniser)
    let first = Task { await photo.read(picture) }
    while await recogniser.asked < 1 { await Task.yield() }
    photo.draft.discard()
    await recogniser.answer(seen)
    await first.value
    #expect(photo.draft.state == .discarded)
  }

  @Test func nothingIsKeptToShowOfFoodsThatWereNotGiven() async {
    let photo = keeper(ScriptedFoodRecogniser([seen]))
    await photo.read(picture)
    // Refused, as a food is not in the list.
    photo.finish()
    photo.draft.discard()
    #expect(photo.rows == nil)
    #expect(photo.total == .zero)
  }

  @Test func whatWasGivenIsStillThereToShowWhileTheScreenCloses() async {
    let photo = keeper(ScriptedFoodRecogniser([seen]))
    await photo.read(picture)
    // Not to be given while a food is not in the list.
    photo.finish()
    #expect(photo.draft.state != .given)
    photo.draft.remove(photo.draft.rows[1].id)
    let shown = photo.rows
    photo.finish()
    #expect(photo.draft.state == .given)
    #expect(photo.rows == shown)
    #expect(photo.total == shown?.compactMap(\.energy).reduce(.zero, +))
  }
}
