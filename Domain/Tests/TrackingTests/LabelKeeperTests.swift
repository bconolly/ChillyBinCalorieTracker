import FamilySharing
import Foundation
import TestSupport
import Testing
import Tracking

private let picture = Data([1, 2, 3])
/// One column with one unit, which nothing on the label backs up.
private let unsure = lines(["Per serve", "Energy 1050 kJ"])

private struct Failing: LabelTextReader {
  let error: any Error & Sendable

  func read(_ picture: Data, detail: LabelTextDetail) throws -> [LabelPiece] { throw error }
}

/// Answers only when it is told to.
private actor HeldReader: LabelTextReader {
  private(set) var reads = 0
  private var waiting: [CheckedContinuation<[LabelPiece], Never>] = []

  func read(_ picture: Data, detail: LabelTextDetail) async -> [LabelPiece] {
    reads += 1
    return await withCheckedContinuation { waiting.append($0) }
  }

  func answer(_ pieces: [LabelPiece]) {
    waiting.removeFirst().resume(returning: pieces)
  }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct LabelKeeperTests {
  @Test func readsThePictureIntoAProposal() async throws {
    let reader = ScriptedLabelReader([unsure])
    let keeper = keeperWithNoModel(reader)
    #expect(keeper.proposal == nil)
    #expect(keeper.crop == .whole)
    await keeper.read(picture)
    #expect(keeper.proposal?.read == kilojoules(1050))
    #expect(keeper.proposal?.needsChecking == true)
    #expect(keeper.crop == LabelCrop(unsure))
    #expect(await reader.details == [.full, .quick])
    // Once proposed, nothing is read again, so what was changed is kept.
    keeper.draft.rename("Bar")
    await keeper.read(picture)
    #expect(await reader.details == [.full, .quick])
    #expect(keeper.proposal?.name == "Bar")
  }

  @Test(arguments: [
    (TimedOut() as any Error & Sendable, MealDraft.Reason.tookTooLong),
    (UnreadablePicture(), .unreadablePicture),
  ])
  func saysWhyAReadFailed(error: any Error & Sendable, reason: MealDraft.Reason) async {
    let keeper = keeperWithNoModel(Failing(error: error))
    await keeper.read(picture)
    #expect(keeper.draft.state == .unavailable(reason))
  }

  @Test func aPictureWithNoLabelCanBeTakenAgain() async {
    let keeper = keeperWithNoModel(ScriptedLabelReader([[], [], unsure]))
    await keeper.read(picture)
    #expect(keeper.draft.state == .unavailable(.noEnergyFound))
    keeper.draft.retake()
    await keeper.read(picture)
    #expect(keeper.proposal != nil)
  }

  @Test func anAnswerForAnEarlierPictureChangesNothing() async {
    let reader = HeldReader()
    let keeper = keeperWithNoModel(reader)
    let first = Task { await keeper.read(picture) }
    while await reader.reads < 1 { await Task.yield() }
    keeper.draft.discard()
    await reader.answer(unsure)
    await first.value
    #expect(keeper.draft.state == .discarded)
    #expect(keeper.crop == .whole)
  }

  @Test func whatWasGivenIsStillThereToShowWhileTheScreenCloses() async throws {
    let keeper = keeperWithNoModel(ScriptedLabelReader([unsure]))
    await keeper.read(picture)
    // Not to be given until it is confirmed.
    keeper.finish()
    #expect(keeper.draft.state != .given)
    keeper.draft.confirm()
    let shown = keeper.proposal
    keeper.finish()
    #expect(keeper.draft.state == .given)
    #expect(keeper.proposal == shown)
  }
}

@MainActor @Suite struct LabelLimitTests {
  @Test(arguments: [("Per serve", Energy.mostPerMeal), ("Per 100 g", Rules.mostEnergyPer100g)])
  func saysTheMostItsNumberCanBe(heading: String, most: Energy) async {
    let keeper = keeperWithNoModel(ScriptedLabelReader([lines([heading, "Energy 1050 kJ"])]))
    await keeper.read(picture)
    #expect(keeper.proposal?.limit == most)
  }
}
