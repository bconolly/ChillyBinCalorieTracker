import SwiftUI
import Tracking

/// The app's two switches. They are on the Goal tab whatever that shows.
struct SettingsCard: View {
  let model: GoalModel
  @Environment(AppLockKeeper.self) private var keeper
  @State private var problem: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardRows {
        row(
          "Show energy in kJ",
          isOn: Binding(
            get: { @MainActor in model.unit == .kilojoules },
            set: { @MainActor isOn in save(isOn ? .kilojoules : .calories) }))
        row(
          "Require Face ID",
          isOn: Binding(
            get: { @MainActor in keeper.lock.isOn },
            set: { @MainActor isOn in setRequired(isOn) })
        )
        .disabled(keeper.isChecking)
      }
      if let problem {
        CardNotes {
          Text(problem).foregroundStyle(Theme.Pair.body.text.color)
        }
      }
    }
  }

  private func row(_ title: String, isOn: Binding<Bool>) -> some View {
    Toggle(title, isOn: isOn)
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
  }

  private func save(_ unit: EnergyUnit) {
    Task {
      do {
        try await model.save(unit)
        problem = nil
      } catch {
        problem = Self.notSaved
      }
    }
  }

  private func setRequired(_ isOn: Bool) {
    Task {
      problem = await keeper.setRequired(isOn).map { refusal in
        switch refusal {
        case .noPasscode: "Set a passcode on this iPhone in Settings first."
        case .notSaved: Self.notSaved
        }
      }
    }
  }

  private static let notSaved = "That didn't save. Try the switch again."
}
