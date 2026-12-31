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
}

@MainActor private final class Held {
  var isSaving = false
}
