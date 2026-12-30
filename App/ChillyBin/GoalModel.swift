import Observation
import Tracking

/// What the Goal tab watches. The rules are in `TodayLog` and `GoalDraft`.
@MainActor @Observable final class GoalModel {
  enum State: Equatable {
    case loading, failed
    case unreadableDetails(hasGoal: Bool)
    case ready(GoalDetails?)
  }

  private(set) var state = State.loading
  private(set) var unit = EnergyUnit.calories
  /// What the latest weigh-in came to, for whatever celebrates it.
  private(set) var lastWeighIn: WeighInResult?
  /// The one on screen, until it is left.
  var celebration: Celebration?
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
    await refresh()
  }

  /// Every weigh-in goes through here, so this is where its result is handed on.
  func record(_ weight: Weight) async throws(StoreError) {
    wasWeightKept = nil
    do {
      lastWeighIn = try await log.record(weight)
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
  }

  /// Only where the tab has stopped showing the details, as the sheet closes with it.
  private func note(weightKept: Bool) {
    if case .ready = state { return }
    wasWeightKept = weightKept
  }

  /// Called once no sheet is up, as a celebration must not cover one. A weigh-in is celebrated
  /// at most once.
  func celebrate() {
    guard let result = lastWeighIn else { return }
    lastWeighIn = nil
    celebration = Celebration(result)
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
