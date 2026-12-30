import Observation
import Tracking

/// The switches of Settings while one is checked or saved, and why either did not move.
@MainActor @Observable final class SettingsForm {
  /// Settings is held open meanwhile, so that what went wrong is not lost with it.
  private(set) var isBusy = false
  private(set) var unitProblem: String?
  private(set) var lockProblem: String?

  /// Each of these does nothing, and gives nil, while the other or itself is running.
  @discardableResult
  func save(_ unit: EnergyUnit, to model: GoalModel) -> Task<Void, Never>? {
    run {
      do {
        try await model.save(unit)
        self.unitProblem = nil
      } catch {
        self.unitProblem = Self.notSaved
      }
    }
  }

  @discardableResult
  func setRequired(_ isOn: Bool, with keeper: AppLockKeeper) -> Task<Void, Never>? {
    run {
      self.lockProblem = await keeper.setRequired(isOn).map { refusal in
        switch refusal {
        case .noPasscode: "Set a passcode in the iPhone's own Settings app first."
        case .notSaved: Self.notSaved
        }
      }
    }
  }

  private func run(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never>? {
    guard !isBusy else { return nil }
    // Set before the task starts, so that there is no moment to leave in.
    isBusy = true
    return Task {
      await work()
      isBusy = false
    }
  }

  private static let notSaved = "That didn't save. Try the switch again."
}
