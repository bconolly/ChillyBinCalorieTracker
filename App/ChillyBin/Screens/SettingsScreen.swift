import SwiftUI
import Tracking

/// The way into Settings, at the top right of each tab.
struct SettingsGear: View {
  @Environment(GoalModel.self) private var goal

  var body: some View {
    CornerButton(symbol: "gearshape", label: "Settings") { goal.openSettings() }
  }
}

/// A button of one picture, as at the top of a tab.
struct CornerButton: View {
  let symbol: String
  let label: String
  let action: @MainActor () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.title2)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
    .foregroundStyle(Theme.Pair.link.text.color)
    .accessibilityLabel(label)
  }
}

/// The sheet the gear opens.
struct SettingsScreen: View {
  let model: GoalModel
  @Environment(AppLockKeeper.self) private var keeper
  @State private var isRead = false
  @State private var form = SettingsForm()

  var body: some View {
    BarSheet(button: "Done", placement: .confirmationAction, isEnabled: !form.isBusy) {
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
      await model.readUnit()
      isRead = true
    }
  }

  private var switches: some View {
    Page {
      SettingsCard(heading: "Energy", problem: form.unitProblem) {
        energyRows.disabled(form.isBusy)
      }
      SettingsCard(
        heading: "Privacy", note: "Asks for Face ID or your passcode when you open the app.",
        problem: form.lockProblem
      ) {
        SettingsSwitch(
          title: "Require Face ID",
          isOn: Binding(
            get: { @MainActor in keeper.lock.isOn },
            set: { @MainActor isOn in form.setRequired(isOn, with: keeper) })
        )
        .disabled(form.isBusy || keeper.isChecking)
      }
    }
  }

  /// The switch, or where which way it should be can't be read, a choice that saves over it.
  @ViewBuilder private var energyRows: some View {
    if model.savedUnit != nil {
      SettingsSwitch(
        title: "Show energy in kJ",
        isOn: Binding(
          get: { @MainActor in model.unit == .kilojoules },
          set: { @MainActor isOn in form.save(isOn ? .kilojoules : .calories, to: model) }))
    } else {
      Text("Your saved energy unit couldn't be read. Choose one to use.")
        .foregroundStyle(Theme.Pair.problem.text.color)
        .cardRow()
      ForEach(EnergyUnit.allCases, id: \.self) { unit in
        LinkRow(title: "\(unit.name) (\(unit.symbol))") { form.save(unit, to: model) }
      }
    }
  }
}
