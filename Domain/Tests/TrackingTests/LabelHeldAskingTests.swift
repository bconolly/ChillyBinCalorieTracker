import FamilySharing
import Foundation
import TestSupport
import Testing

@testable import Tracking

private let other = Data([4, 5, 6])

private struct NotExpected: Error {}

/// Answers only when it is told to.
private actor Gate<Value: Sendable> {
  private(set) var waits = 0
  private var waiting: [CheckedContinuation<Value, any Error>] = []

  private var isClosed = false

  func wait() async throws -> Value {
    waits += 1
    if isClosed { throw NotExpected() }
    return try await withCheckedThrowingContinuation { waiting.append($0) }
  }

  func answer(_ result: Result<Value, any Error>) {
    guard !waiting.isEmpty else { return }
    waiting.removeFirst().resume(with: result)
  }

  /// Fails whatever waits from now on, so that a wait that should not be fails a test and does
  /// not hang the run.
  func close() {
    isClosed = true
    for one in waiting { one.resume(throwing: NotExpected()) }
    waiting = []
  }

  /// Gives up after a while, so that a wait that never comes fails a test and not the run.
  func reached(_ count: Int = 1) async throws {
    for _ in 0..<1_000_000 where waits < count { await Task.yield() }
    try #require(waits >= count)
  }
}

private struct Held: LabelTextReader, LabelAsker {
  let full = Gate<[LabelPiece]>()
  let quick = Gate<[LabelPiece]>()
  let model = Gate<LabelAnswer>()

  func read(_ picture: Data, detail: LabelTextDetail) async throws -> [LabelPiece] {
    try await (detail == .full ? full : quick).wait()
  }

  func answer(for picture: Data, within crop: LabelCrop) async throws -> LabelAnswer {
    try await model.wait()
  }

  /// Lets a read through up to the wait numbered `stage`, from 0 to 2.
  func pass(to stage: Int) async throws {
    try await full.reached()
    guard stage > 0 else { return }
    await full.answer(.success(unsureLabel))
    try await quick.reached()
    guard stage > 1 else { return }
    await quick.answer(.success(unreadPanel))
    try await model.reached()
  }

  func answer(stage: Int, _ error: (any Error)? = nil) async {
    switch stage {
    case 0: await full.answer(error.map { .failure($0) } ?? .success(unsureLabel))
    case 1: await quick.answer(error.map { .failure($0) } ?? .success(unreadPanel))
    default: await model.answer(error.map { .failure($0) } ?? .success(servingAnswer("636 kJ")))
    }
  }

  /// Answers the wait numbered `stage`, and fails any that comes after it.
  func answerLast(stage: Int, _ error: (any Error)? = nil) async {
    await answer(stage: stage, error)
    if stage < 1 { await quick.close() }
    if stage < 2 { await model.close() }
  }

  /// How many times anything was asked after `stage`.
  func waitsAfter(_ stage: Int) async -> Int {
    let waits = [await full.waits, await quick.waits, await model.waits]
    return waits.dropFirst(stage + 1).reduce(0, +)
  }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct LabelHeldAskingTests {
  @Test(arguments: 0...2)
  func anAnswerForADiscardedPictureChangesNothingAndAsksNoMore(stage: Int) async throws {
    let held = Held()
    let keeper = LabelKeeper(reader: held, asker: held)
    let reading = Task { await keeper.read(labelPhoto) }
    try await held.pass(to: stage)
    keeper.draft.discard()
    await held.answerLast(stage: stage)
    await reading.value
    #expect(keeper.draft.state == .discarded)
    #expect(keeper.crop == .whole)
    #expect(await held.waitsAfter(stage) == 0)
  }

  /// Whether the one waited for says it was cancelled, or answers all the same.
  @Test(arguments: 0...2, [true, false])
  func aCancelledReadLeavesTheDraftAnalysing(stage: Int, saysSo: Bool) async throws {
    let held = Held()
    let keeper = LabelKeeper(reader: held, asker: held)
    let reading = Task { await keeper.read(labelPhoto) }
    try await held.pass(to: stage)
    reading.cancel()
    await held.answerLast(stage: stage, saysSo ? CancellationError() : nil)
    await reading.value
    #expect(keeper.draft.state == .analysing)
    #expect(keeper.crop == .whole)
    #expect(await held.waitsAfter(stage) == 0)
  }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct LabelPanelGlanceTests {
  @Test func saysWhetherAPhotoShowsAPanelFromAQuickLook() async throws {
    let reader = ScriptedLabelReader([unreadPanel, unsureLabel])
    let keeper = keeperWithNoModel(reader)
    #expect(try await keeper.showsPanel(labelPhoto))
    #expect(try await !keeper.showsPanel(other))
    #expect(await reader.details == [.quick, .quick])
  }

  @Test(arguments: [TimedOut(), UnreadablePicture()] as [any Error])
  func aPhotoThatCannotBeReadShowsNoPanel(error: any Error) async throws {
    let keeper = keeperWithNoModel(ScriptedLabelReader(results: [.failure(error)]))
    #expect(try await !keeper.showsPanel(labelPhoto))
  }

  @Test func aCancellationNobodyAskedForShowsNoPanel() async throws {
    let keeper = keeperWithNoModel(
      ScriptedLabelReader(results: [.failure(CancellationError())]))
    #expect(try await !keeper.showsPanel(labelPhoto))
  }

  /// The looks at a picture that a read takes after each of these, besides its full one.
  private func quickLooks(
    then change: @MainActor (LabelKeeper) async throws -> Data
  ) async throws -> Int {
    let reader = ScriptedLabelReader([
      unreadPanel, unsureLabel, unreadPanel, unreadPanel, unreadPanel,
    ])
    let keeper = LabelKeeper(
      reader: reader, asker: ScriptedLabelAsker([.success(servingAnswer("636 kJ"))]))
    _ = try await keeper.showsPanel(labelPhoto)
    let next = try await change(keeper)
    let before = await reader.details.count
    await keeper.read(next)
    return await reader.details.dropFirst(before).filter { $0 == .quick }.count
  }

  @Test func theQuickLookAtAPanelIsNotTakenTwice() async throws {
    #expect(try await quickLooks { _ in labelPhoto } == 0)
  }

  @Test func whatWasReadOfAPictureIsLetGoForAnotherOne() async throws {
    #expect(try await quickLooks { _ in other } == 1)
    // Even when the first is then read again.
    let afterAnother = try await quickLooks { keeper in
      _ = try await keeper.showsPanel(other)
      return labelPhoto
    }
    #expect(afterAnother == 1)
  }

  @Test func whatWasReadOfADiscardedPictureIsLetGo() async throws {
    let reader = ScriptedLabelReader([unreadPanel])
    let keeper = keeperWithNoModel(reader)
    _ = try await keeper.showsPanel(labelPhoto)
    #expect(keeper.holdsWhatWasRead)
    keeper.draft.discard()
    #expect(!keeper.holdsWhatWasRead)
  }

  @Test func nothingReadOfAPictureIsHeldPastItsUse() async throws {
    let food = keeperWithNoModel(ScriptedLabelReader([unsureLabel]))
    _ = try await food.showsPanel(labelPhoto)
    #expect(!food.holdsWhatWasRead)
    let label = LabelKeeper(
      reader: ScriptedLabelReader([unreadPanel, unsureLabel]),
      asker: ScriptedLabelAsker([.success(servingAnswer("636 kJ"))]))
    _ = try await label.showsPanel(labelPhoto)
    #expect(label.holdsWhatWasRead)
    await label.read(labelPhoto)
    #expect(!label.holdsWhatWasRead)
  }

  @Test func aLookThatEndsAfterADiscardKeepsNothing() async throws {
    let held = Held()
    let keeper = keeperWithNoModel(held)
    let look = Task { try await keeper.showsPanel(labelPhoto) }
    try await held.quick.reached()
    keeper.draft.discard()
    await held.quick.answer(.success(unreadPanel))
    _ = try await look.value
    #expect(!keeper.holdsWhatWasRead)
  }

  @Test func aLookCancelledWhileItWasTakenIsNotAnAnswer() async throws {
    let held = Held()
    let keeper = keeperWithNoModel(held)
    let look = Task { try await keeper.showsPanel(labelPhoto) }
    try await held.quick.reached()
    look.cancel()
    await held.quick.answer(.success(unreadPanel))
    await #expect(throws: CancellationError.self) { try await look.value }
    #expect(!keeper.holdsWhatWasRead)
  }

  @Test(arguments: [true, false])
  func aLookThatIsNoLongerWantedFindsNoLabel(isCancelled: Bool) async throws {
    let held = Held()
    let keeper = keeperWithNoModel(held)
    let look = Task { try await keeper.showsPanel(labelPhoto) }
    try await held.quick.reached()
    if isCancelled { look.cancel() } else { keeper.draft.discard() }
    await held.quick.answer(.success(unreadPanel))
    _ = try? await look.value
    #expect(!keeper.foundPanel)
  }

  @Test func readingAnotherPictureLetsGoAtOnce() async throws {
    let held = Held()
    let keeper = keeperWithNoModel(held)
    let look = Task { try await keeper.showsPanel(labelPhoto) }
    try await held.quick.reached()
    await held.quick.answer(.success(unreadPanel))
    _ = try await look.value
    let reading = Task { await keeper.read(other) }
    try await held.full.reached()
    #expect(!keeper.holdsWhatWasRead)
    await held.full.answer(.success(unsureLabel))
    // Not sure, so the smaller copy is read before the model would be asked.
    try await held.quick.reached(2)
    await held.quick.answer(.success(unreadPanel))
    await reading.value
  }

  /// A look at another picture that ends while one is being read.
  @Test func neverUsesWhatWasReadOfAnotherPicture() async throws {
    let held = Held()
    let keeper = LabelKeeper(reader: held, asker: held)
    let reading = Task { await keeper.read(labelPhoto) }
    try await held.full.reached()
    let look = Task { try await keeper.showsPanel(other) }
    try await held.quick.reached()
    await held.quick.answer(.success(unreadPanel))
    _ = try await look.value
    await held.full.answer(.success(unsureLabel))
    // A second quick read, for the picture being read.
    try await held.quick.reached(2)
    await held.quick.answer(.success(unreadPanel))
    try await held.model.reached()
    await held.model.answer(.success(servingAnswer("636 kJ")))
    await reading.value
    #expect(keeper.proposal?.read == kilojoules(636))
  }
}
