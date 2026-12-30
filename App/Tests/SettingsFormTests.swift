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

/// Its unit cannot be read until another is saved over it.
private actor DamagedUnitStore: TrackerStore {
  private var unit: Result<EnergyUnit, StoreError> = .failure(.unreadableData)

  func read() -> TrackerData { TrackerData(unit: unit) }

  func requiresUnlock() -> Bool { false }

  func commit(_ changes: [TrackerChange]) {
    for case .saveUnit(let new) in changes { unit = .success(new) }
  }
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

  @Test(arguments: EnergyUnit.allCases)
  func choosingAUnitRepairsOneThatCannotBeRead(unit: EnergyUnit) async {
    let model = GoalModel(log: log(on: DamagedUnitStore()))
    await model.readUnit()
    #expect(model.savedUnit == nil)
    let form = SettingsForm()
    await form.save(unit, to: model)?.value
    #expect(model.savedUnit == unit)
    #expect(form.unitProblem == nil)
  }

  /// A part-filled form on the tab would go with its details, if a read of them failed.
  @Test func savingAUnitLeavesWhatTheTabShows() async throws {
    let model = GoalModel(log: log(on: try SwiftDataStore(folder: newFolder())))
    try await model.save(.kilojoules)
    #expect(model.savedUnit == .kilojoules)
    #expect(model.state == .loading)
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
