import SwiftUI
import Tracking

/// The way into Settings, at the top right of each tab.
struct SettingsGear: View {
  @Environment(GoalModel.self) private var goal

  var body: some View {
    Button {
      goal.openSettings()
    } label: {
      Image(systemName: "gearshape")
        .font(.title2)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
    .foregroundStyle(Theme.Pair.link.text.color)
    .accessibilityLabel("Settings")
  }
}

/// The sheet the gear opens.
struct SettingsScreen: View {
  let model: GoalModel
  @Environment(AppLockKeeper.self) private var keeper
  @State private var isRead = false
  @State private var unitProblem: String?
  @State private var lockProblem: String?

  var body: some View {
    BarSheet(button: "Done", placement: .confirmationAction) {
      Group {
        // Not before the unit is read, or its switch could show the wrong way.
        if isRead {
          switches
        } else {
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .navigationTitle("Settings")
    }
    .task {
      await model.refresh()
      isRead = true
    }
  }

  private var switches: some View {
    Page {
      SettingsCard(
        heading: "Energy", title: "Show energy in kJ",
        isOn: Binding(
          get: { @MainActor in model.unit == .kilojoules },
          set: { @MainActor isOn in save(isOn ? .kilojoules : .calories) }),
        problem: unitProblem)
      SettingsCard(
        heading: "Privacy", title: "Require Face ID",
        isOn: Binding(
          get: { @MainActor in keeper.lock.isOn },
          set: { @MainActor isOn in setRequired(isOn) }),
        isWaiting: keeper.isChecking,
        note: "Asks for Face ID or your passcode when you open the app.",
        problem: lockProblem)
    }
  }

  private func save(_ unit: EnergyUnit) {
    Task {
      do {
        try await model.save(unit)
        unitProblem = nil
      } catch {
        unitProblem = Self.notSaved
      }
    }
  }

  private func setRequired(_ isOn: Bool) {
    Task {
      lockProblem = await keeper.setRequired(isOn).map { refusal in
        switch refusal {
        case .noPasscode: "Set a passcode on this iPhone in Settings first."
        case .notSaved: Self.notSaved
        }
      }
    }
  }

  private static let notSaved = "That didn't save. Try the switch again."
}
