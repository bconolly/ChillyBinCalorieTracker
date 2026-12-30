import Observation
import Tracking

/// "Record weight" while it is being picked and saved.
@MainActor @Observable final class WeighInForm {
  var pick: WeightPick
  /// One for the form, so that a second tap records nothing.
  let saving = Saving()

  init(last: Weight) {
    pick = WeightPick(last)
  }

  /// Does nothing, and gives nil, with no weight picked or while a save is running.
  @discardableResult
  func save(to model: GoalModel, then saved: @escaping @MainActor () -> Void) -> Task<Void, Never>?
  {
    guard let weight = pick.weight else { return nil }
    return saving.start {
      try await model.record(weight)
      saved()
    }
  }
}
