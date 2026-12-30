import Foundation
import Testing
import Tracking

@testable import ChillyBin

/// Made up.
private func person(_ kilograms: Double) throws -> Profile {
  try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: 170)), gender: .female,
    weight: #require(Weight(kilograms: kilograms)), activity: .mostlySitting)
}

/// Details of 82 kg and a goal of 74 kg.
@MainActor private func savedGoal(on store: any TrackerStore) async throws -> (GoalModel, TodayLog)
{
  let log = TodayLog(clock: SystemClock()) { store }
  let profile = try person(82)
  try await log.save(profile)
  try await log.save(
    GoalPlan.planned(
      profile: profile, goal: #require(Weight(kilograms: 74)),
      target: #require(Energy(calories: 1800)), over: nil))
  let model = GoalModel(log: log)
  await model.refresh()
  return (model, log)
}

private func newStore() throws -> SwiftDataStore {
  try SwiftDataStore(folder: newFolder())
}

@MainActor private func picked(_ kilograms: Int) throws -> WeighInForm {
  let form = WeighInForm(last: try person(82).weight)
  form.pick.kilograms = kilograms
  return form
}

@MainActor private func openSheet(on model: GoalModel) throws {
  guard case .ready(let details?) = model.state else {
    Issue.record("not ready")
    return
  }
  model.open(.weight, details)
}

/// As the screen does: the sheet is cleared, and says later that it has gone.
@MainActor private func closeSheet(on model: GoalModel) {
  model.sheet = nil
  model.sheetClosed()
}

@MainActor @Suite struct WeighInFormTests {
  @Test func theWheelsStartAtTheLastWeight() throws {
    let form = WeighInForm(last: try person(82.4).weight)
    #expect(form.pick.kilograms == 82)
    #expect(form.pick.tenth == 4)
  }

  @Test func twoTapsRecordOneWeighInAndGiveOneResult() async throws {
    let store = try newStore()
    let (model, _) = try await savedGoal(on: store)
    let form = try picked(80)
    var saves = 0
    let first = form.save(to: model) { saves += 1 }
    let second = form.save(to: model) { saves += 1 }
    #expect(second == nil)
    await first?.value
    #expect(saves == 1)
    #expect(try await store.read().weighIns.get().count == 1)
    #expect(model.celebration?.milestone == .quarter(1))
  }

  /// An About you form opened from these details cannot put the older weight back.
  @Test func theTabsDetailsHaveTheNewWeightOnceSaved() async throws {
    let (model, log) = try await savedGoal(on: newStore())
    try await picked(80).save(to: model) {}?.value
    guard case .ready(let details?) = model.state else {
      Issue.record("not ready")
      return
    }
    #expect(details.saved.profile.weight.kilograms == 80)
    #expect(details.saved.weighedOn == log.clock.today)
  }

  @Test func aMilestoneIsCelebratedOnceItsSheetHasGone() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    #expect(model.celebration == nil)
    closeSheet(on: model)
    #expect(model.celebration?.milestone == .quarter(1))
    model.celebration = nil
    model.sheetClosed()
    #expect(model.celebration == nil)
  }

  @Test func aWeighInThatPassesNothingIsNotCelebrated() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(81).save(to: model) {}?.value
    closeSheet(on: model)
    #expect(model.celebration == nil)
  }

  /// The first sheet says it has gone only after the next was opened.
  @Test func nothingGoesUpOverASheetOpenedWhileAnotherWasLeaving() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    model.sheet = nil
    try openSheet(on: model)
    model.sheetClosed()
    #expect(model.celebration == nil)
    closeSheet(on: model)
    #expect(model.celebration?.milestone == .quarter(1))
  }

  /// The weigh-in sheet is still closing when Today's "Log a meal" is tapped.
  @Test func nothingGoesUpOverTodaysSheet() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    model.sheet = nil
    model.openLog()
    #expect(model.isLogging)
    model.sheetClosed()
    #expect(model.celebration == nil)
    model.isLogging = false
    model.logClosed()
    #expect(model.celebration?.milestone == .quarter(1))
  }

  /// Today's sheet says it has gone only after it was asked for again.
  @Test func todaysSheetOpenedAgainWhileLeavingStillHoldsTheCelebration() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    model.openLog()
    model.isLogging = false
    model.openLog()
    model.logClosed()
    try await picked(80).save(to: model) {}?.value
    #expect(model.celebration == nil)
    model.isLogging = false
    model.logClosed()
    #expect(model.celebration?.milestone == .quarter(1))
  }

  @Test func nothingGoesUpOverSettings() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    model.sheet = nil
    model.openSettings()
    #expect(model.isInSettings)
    model.sheetClosed()
    #expect(model.celebration == nil)
    model.isInSettings = false
    model.settingsClosed()
    #expect(model.celebration?.milestone == .quarter(1))
  }

  @Test func aWeighInAfterACancelledSheetIsCelebrated() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    closeSheet(on: model)
    #expect(model.celebration == nil)
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    closeSheet(on: model)
    #expect(model.celebration?.milestone == .quarter(1))
  }

  @Test func aSaveThatFinishesAfterItsSheetHasGoneIsCelebratedAtOnce() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    closeSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    #expect(model.celebration?.milestone == .quarter(1))
  }

  @Test(arguments: [77, 81])
  func aWaitingMilestoneIsNotLostToALaterWeighIn(later: Int) async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    try await picked(80).save(to: model) {}?.value
    try await picked(later).save(to: model) {}?.value
    closeSheet(on: model)
    #expect(model.celebration?.milestone == .quarter(later == 77 ? 2 : 1))
    let new = later == 77 ? "arms, feet and a chilly bin" : "arms and feet"
    #expect(model.celebration?.newWords == "New: \(new).")
  }

  @Test func closingAnEarlierSheetLeavesTheLaterOneOpen() async throws {
    let (model, _) = try await savedGoal(on: newStore())
    try openSheet(on: model)
    let first = try #require(model.sheet)
    try openSheet(on: model)
    model.sheet.close(first)
    #expect(model.sheet != nil)
  }

  @Test func aFailedSaveSaysSoAndGivesNoResult() async throws {
    let store = try newStore()
    // With no details saved, the store refuses.
    let model = GoalModel(log: TodayLog(clock: SystemClock()) { store })
    let form = try picked(80)
    var saves = 0
    await form.save(to: model) { saves += 1 }?.value
    #expect(saves == 0)
    #expect(form.saving.failed)
    #expect(!form.saving.isRunning)
    #expect(model.celebration == nil)
    #expect(try await store.read().weighIns.get().isEmpty)
  }

  @Test func detailsFoundToBeUnreadableOnSavingAreShownAsSuch() async throws {
    let (model, _) = try await savedGoal(on: DamagedOnSaveStore())
    try await picked(80).save(to: model) {}?.value
    #expect(model.state == .unreadableDetails(hasGoal: true))
    #expect(model.weighInNote == "Your weight wasn't recorded.")
  }

  @Test func detailsFoundToBeUnreadableOnceRecordedSayTheWeightWasKept() async throws {
    let (model, _) = try await savedGoal(on: DamagedOnSaveStore(keeps: true))
    try await picked(80).save(to: model) {}?.value
    #expect(model.state == .unreadableDetails(hasGoal: true))
    #expect(model.weighInNote == "Your weight was recorded.")
    try await model.save(person(80))
    #expect(model.weighInNote == nil)
  }

  /// The details may still not be readable after they are saved again.
  @Test func savingDetailsAgainDropsWhatWasSaidOfTheWeighIn() async throws {
    let (model, _) = try await savedGoal(on: DamagedOnSaveStore(staysDamaged: true))
    try await picked(80).save(to: model) {}?.value
    try await model.save(person(80))
    #expect(model.state == .unreadableDetails(hasGoal: true))
    #expect(model.weighInNote == nil)
  }
}

/// Reads well until a weigh-in is tried, as if the details were damaged in between. With
/// `keeps`, the weigh-in is saved first.
private actor DamagedOnSaveStore: TrackerStore {
  private let keeps: Bool
  private let staysDamaged: Bool
  private var profile: Result<SavedProfile?, StoreError> = .success(nil)
  private var goal = Goal.notSet

  init(keeps: Bool = false, staysDamaged: Bool = false) {
    self.keeps = keeps
    self.staysDamaged = staysDamaged
  }

  func read() -> TrackerData { TrackerData(profile: profile, goal: .success(goal)) }

  func requiresUnlock() -> Bool { false }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {
    for change in changes {
      switch change {
      case .saveProfile(let new): profile = .success(new)
      case .replaceProfile(let new):
        if !staysDamaged { profile = .success(new) }
      case .saveGoal(let change): goal = change.open
      case .recordWeight:
        profile = .failure(.unreadableData)
        if !keeps { throw .unreadableData }
      default: break
      }
    }
  }
}
