import Testing
import Tracking

@testable import ChillyBin

/// Reads as told and saves nothing.
private struct RefusingStore: TrackerStore {
  var data = TrackerData()
  func read() -> TrackerData { data }
  func requiresUnlock() -> Bool { false }
  func commit(_ changes: [TrackerChange]) throws(StoreError) { throw .cannotSave }
}

private struct FixedUnlock: DeviceUnlock {
  var hasPasscode = true
  var passes = true
  func canCheck() -> Bool { hasPasscode }
  func check() -> Bool { passes }
}

@MainActor private func log(on store: any TrackerStore) -> TodayLog {
  TodayLog(clock: SystemClock()) { store }
}

@MainActor @Suite struct SettingsFormTests {
  @Test func readingTheUnitLeavesWhatTheTabShows() async throws {
    let model = GoalModel(log: log(on: try SwiftDataStore(folder: newFolder())))
    await model.readUnit()
    #expect(model.savedUnit == .calories)
    #expect(model.state == .loading)
  }

  @Test func aUnitThatCannotBeReadIsNotKnown() async {
    let data = TrackerData(unit: .failure(.unreadableData))
    let model = GoalModel(log: log(on: RefusingStore(data: data)))
    await model.readUnit()
    #expect(model.savedUnit == nil)
    #expect(model.unit == .calories)
  }

  @Test func isBusyFromTheTapUntilTheUnitIsSaved() async throws {
    let model = GoalModel(log: log(on: try SwiftDataStore(folder: newFolder())))
    let form = SettingsForm()
    let saving = form.save(.kilojoules, to: model)
    #expect(form.isBusy)
    #expect(form.save(.calories, to: model) == nil)
    await saving?.value
    #expect(!form.isBusy)
    #expect(form.unitProblem == nil)
    #expect(model.savedUnit == .kilojoules)
  }

  @Test func aUnitThatDoesNotSaveSaysSoAndLetsGo() async {
    let form = SettingsForm()
    await form.save(.kilojoules, to: GoalModel(log: log(on: RefusingStore())))?.value
    #expect(!form.isBusy)
    #expect(form.unitProblem == "That didn't save. Try the switch again.")
  }

  @Test(arguments: [
    (FixedUnlock(hasPasscode: false), "Set a passcode in the iPhone's own Settings app first."),
    (FixedUnlock(passes: false), nil),
    (FixedUnlock(), "That didn't save. Try the switch again."),
  ])
  private func everyEndOfSwitchingTheLockLetsGo(device: FixedUnlock, says: String?) async {
    let keeper = AppLockKeeper(log: log(on: RefusingStore()), device: device)
    await keeper.read()
    let form = SettingsForm()
    let switching = form.setRequired(true, with: keeper)
    #expect(form.isBusy)
    await switching?.value
    #expect(!form.isBusy)
    #expect(form.lockProblem == says)
    #expect(!keeper.lock.isOn)
  }
}
