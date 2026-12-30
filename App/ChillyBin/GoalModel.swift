import Foundation
import Observation
import Tracking

/// What the Goal tab watches. The rules are in `TodayLog` and `GoalDraft`.
@MainActor @Observable final class GoalModel {
  /// A sheet over the tab, with what was saved when it was opened. Each opening has an id of its
  /// own, so that a save that finishes late closes no later sheet.
  struct OpenSheet: Identifiable {
    enum Kind { case details, goal, weight }

    let id = UUID()
    let kind: Kind
    let saved: GoalDetails
  }

  enum State: Equatable {
    case loading, failed
    case unreadableDetails(hasGoal: Bool)
    case ready(GoalDetails?)
  }

  private(set) var state = State.loading
  private(set) var unit = EnergyUnit.calories
  /// The one on screen, until it is left.
  var celebration: Celebration?
  /// Set through `open`. Cleared as its sheet starts to leave.
  var sheet: OpenSheet?
  /// Until the last sheet has gone from the screen, which is after `sheet` is cleared.
  private var isSheetUp = false
  /// Today's "Log a meal" sheet and Settings, held here as nothing may be celebrated over
  /// them either.
  private var logSheet = HeldSheet()
  private var settingsSheet = HeldSheet()
  /// What has yet to be celebrated.
  private var waiting: Celebration?
  /// Whether a weigh-in was kept, when the tab could not show the details after it.
  private var wasWeightKept: Bool?
  private let log: TodayLog

  init(log: TodayLog) {
    self.log = log
  }

  /// What to say of a weigh-in whose sheet gave way to what can't be read.
  var weighInNote: String? {
    wasWeightKept.map { $0 ? "Your weight was recorded." : "Your weight wasn't recorded." }
  }

  /// A failure leaves everything saved where it is.
  func refresh() async {
    // A unit that cannot be read does not stop the details being shown.
    unit = (try? await log.unit()) ?? .calories
    do {
      state = .ready(try await log.details())
      wasWeightKept = nil
    } catch {
      if let hasGoal = await log.goalBesideUnreadableDetails() {
        state = .unreadableDetails(hasGoal: hasGoal)
      } else {
        state = .failed
      }
    }
  }

  func save(_ profile: Profile) async throws(StoreError) {
    // The form is only reached from there once the person has been told.
    if case .unreadableDetails = state {
      try await log.replaceDetails(profile)
    } else {
      try await log.save(profile)
    }
    // The details have been given again, so what was said of a weigh-in no longer holds.
    wasWeightKept = nil
    await refresh()
  }

  /// Every weigh-in goes through here, so this is where a milestone is picked up.
  func record(_ weight: Weight) async throws(StoreError) {
    wasWeightKept = nil
    do {
      if let new = Celebration(try await log.record(weight)) {
        waiting = waiting.map { $0.followed(by: new) } ?? new
      }
    } catch {
      // So that the tab says what can't be read. After any other failure it stays as it was.
      if error == .unreadableData {
        await refresh()
        note(weightKept: false)
      }
      throw error
    }
    await refresh()
    note(weightKept: true)
    // For a save that finishes after its sheet has gone.
    celebrate()
  }

  func open(_ kind: OpenSheet.Kind, _ details: GoalDetails) {
    isSheetUp = true
    sheet = OpenSheet(kind: kind, saved: details)
  }

  /// Said once a sheet has gone, which can be after the next one was opened.
  func sheetClosed() {
    guard sheet == nil else { return }
    isSheetUp = false
    celebrate()
  }

  /// Set through `openLog`, and cleared as the sheet starts to leave.
  var isLogging: Bool {
    get { logSheet.isAsked }
    set { logSheet.isAsked = newValue }
  }

  func openLog() {
    logSheet.open()
  }

  /// Said once Today's sheet has gone.
  func logClosed() {
    logSheet.gone()
    celebrate()
  }

  /// Set through `openSettings`, and cleared as the sheet starts to leave.
  var isInSettings: Bool {
    get { settingsSheet.isAsked }
    set { settingsSheet.isAsked = newValue }
  }

  func openSettings() {
    settingsSheet.open()
  }

  /// Said once Settings has gone.
  func settingsClosed() {
    settingsSheet.gone()
    celebrate()
  }

  /// Only where the tab has stopped showing the details, as the sheet closes with it.
  private func note(weightKept: Bool) {
    if case .ready = state { return }
    wasWeightKept = weightKept
  }

  /// Nothing goes up over a sheet, and what waits is kept until it can.
  private func celebrate() {
    guard !isSheetUp, !logSheet.isUp, !settingsSheet.isUp, let new = waiting else { return }
    waiting = nil
    celebration = celebration.map { $0.followed(by: new) } ?? new
  }

  func save(_ unit: EnergyUnit) async throws(StoreError) {
    try await log.save(unit)
    await refresh()
  }

  func save(_ plan: GoalPlan) async throws(StoreError) {
    try await log.save(plan)
    await refresh()
  }
}
