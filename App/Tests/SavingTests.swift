import Foundation
import SwiftUI
import Testing
import Tracking

@testable import ChillyBin

@MainActor @Suite struct SavingTests {
  @Test func doesNothingWhileASaveIsRunning() async {
    let saving = Saving()
    var saves = 0
    let first = saving.start { saves += 1 }
    let second = saving.start { saves += 1 }
    #expect(second == nil)
    await first?.value
    #expect(saves == 1)
  }

  /// The screen can only be left again once a failed save is no longer running.
  @Test func aSaveThatThrowsStopsRunningAndSaysItFailed() async {
    struct Refused: Error {}
    let saving = Saving()
    let save = saving.start { throw Refused() }
    #expect(saving.isRunning)
    await save?.value
    #expect(!saving.isRunning)
    #expect(saving.failed)
  }

  /// "Add another food" and "Save meal" pressed together must not leave "Cancel" off, as the
  /// sheet is then held for a save that never starts.
  @Test func aMealIsNotHeldAsSavingWhileAnotherSaveRuns() async throws {
    let held = Held()
    var builder = MealBuilder(clock: SystemClock(), logged: [])
    try builder.add(MealFood(name: "Toast", energy: #require(Energy(calories: 80))))
    let log = TodayLog(clock: SystemClock()) { () throws(StoreError) -> any TrackerStore in
      throw .cannotOpen
    }
    let taker = FoodTaker(
      model: TodayModel(log: log), builder: .constant(builder),
      isSaving: Binding(get: { held.isSaving }, set: { held.isSaving = $0 }),
      isFirst: false, onSaved: {}, onListed: {})
    let saving = Saving()
    let first = saving.start {}
    try taker.saveListed(with: saving)
    #expect(!held.isSaving)
    await first?.value
  }

  @Test func aFailedSaveSaysWhatIsStillThereAndWhichButtonTriesAgain() async {
    struct Refused: Error {}
    let saving = Saving()
    #expect(saving.failureWords("Your choices are", again: "Save") == nil)
    await saving.start { throw Refused() }?.value
    #expect(
      saving.failureWords("Your choices are", again: "Save")
        == "That didn't save. Your choices are still here, so try Save again.")
  }

  @Test(arguments: [FoodTaker.Way.saveMeal, .addAnother])
  func aFoodThatCannotGoIntoTheMealGivesWhy(way: FoodTaker.Way) throws {
    let most = try MealFood(name: "Feast", energy: .mostPerMeal)
    var builder = MealBuilder(clock: SystemClock(), logged: [])
    try builder.add(most)
    // Saving is of this meal and one more, as for a food added to it.
    let taker = taker(builder, isFirst: true)
    #expect(taker.put(most, way, with: Saving()) == Meal.FoodsRefusal.tooMuchEnergy.words)
  }

  @Test(.timeLimit(.minutes(1)))
  func aMealSavedThroughATakerBuiltForYesterdayEarnsNothing() async throws {
    let folder = URL.temporaryDirectory.appending(
      path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try SwiftDataStore(folder: folder)
    let log = TodayLog(clock: SystemClock()) { () throws(StoreError) -> any TrackerStore in store }
    let yesterday = SystemClock().today.adding(days: -1)
    let before = try await store.read().growth
    let (saves, save) = AsyncStream.makeStream(of: Void.self)
    let taker = FoodTaker(
      model: TodayModel(log: log),
      builder: .constant(MealBuilder(missedOn: yesterday, logged: [])),
      isSaving: .constant(false), isFirst: true, onSaved: { save.yield() }, onListed: {})
    try taker.take(
      [MealFood(name: "Toast", energy: #require(Energy(calories: 80)))], with: Saving())
    var done = saves.makeAsyncIterator()
    _ = await done.next()
    let after = try await store.read()
    #expect(after.meals.map(\.day) == [yesterday])
    #expect(after.growth == before)
  }

  @Test func onlyTheFirstFoodIsOfferedAnother() {
    let builder = MealBuilder(clock: SystemClock(), logged: [])
    #expect(taker(builder, isFirst: true).ifFirst(1) == 1)
    #expect(taker(builder, isFirst: false).ifFirst(1) == nil)
  }

  /// What is wrong with the food now comes before what was said of an earlier try.
  @Test func theReasonItCannotBeSavedNowIsShownFirst() {
    #expect(LabelResultScreen.note(problem: "a", refusal: "b", failure: "c") == "a")
    #expect(LabelResultScreen.note(problem: nil, refusal: "b", failure: "c") == "b")
    #expect(LabelResultScreen.note(problem: nil, refusal: nil, failure: "c") == "c")
  }

  /// Finishing the draft before then would leave nothing to try again with.
  @Test func aPhotosFoodsAreFinishedWithOnlyOnceTheyAreInTheMeal() async throws {
    let foods = try ["Rice", "Peas"].map { try MealFood(name: $0, energy: .mostPerMeal) }
    let held = Held()
    let submission = Submission()
    let taker = FoodTaker(
      model: taker(MealBuilder(clock: SystemClock(), logged: []), isFirst: false).model,
      builder: Binding(get: { held.builder }, set: { held.builder = $0 }),
      isSaving: .constant(false), isFirst: false, onSaved: {}, onListed: {})
    let done: @MainActor () -> Void = { held.finished += 1 }
    submission.submit(taker, done: done, keep: { $0.put(foods, .saveMeal, with: $1) })
    #expect(submission.refusal == Meal.FoodsRefusal.tooMuchEnergy.words)
    #expect(held.finished == 0 && held.builder.items.isEmpty)
    submission.submit(
      taker, done: done, keep: { $0.put([foods[0]], .addAnother, with: $1) })
    #expect(submission.refusal == nil)
    while held.finished == 0 { await Task.yield() }
    #expect(held.builder.items.map(\.food.name) == ["Rice"])
  }

  /// Someone who cannot see the screen is told at once why it cannot be saved yet.
  @Test func foodsThatArriveAreReadOutWithWhatIsWrongWithThem() {
    let said = PhotoResultScreen.arrivalWords(total: "About 5 calories", problem: nil)
    #expect(said == "Check your meal. About 5 calories")
    #expect(
      PhotoResultScreen.arrivalWords(total: "About 5 calories", problem: "Choose a food.")
        == "Check your meal. About 5 calories. Choose a food.")
  }

  @Test func removingTheLastFoodAlsoReadsOutWhatTheScreenThenSays() {
    #expect(PhotoResultScreen.removalWords("Rice", left: nil) == "Removed Rice")
    #expect(
      PhotoResultScreen.removalWords("Rice", left: .allRemoved)
        == "Removed Rice. No foods left. Type in what you ate, or take another photo.")
  }

  private func taker(_ builder: MealBuilder, isFirst: Bool) -> FoodTaker {
    let log = TodayLog(clock: SystemClock()) { () throws(StoreError) -> any TrackerStore in
      throw .cannotOpen
    }
    return FoodTaker(
      model: TodayModel(log: log), builder: .constant(builder), isSaving: .constant(false),
      isFirst: isFirst, onSaved: {}, onListed: {})
  }
}

@MainActor private final class Held {
  var isSaving = false
  var builder = MealBuilder(clock: SystemClock(), logged: [])
  var finished = 0
}
