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
      SettingsCard(
        heading: "Energy", title: "Show energy in kJ",
        isOn: Binding(
          get: { @MainActor in model.unit == .kilojoules },
          set: { @MainActor isOn in form.save(isOn ? .kilojoules : .calories, to: model) }),
        isWaiting: form.isBusy,
        unread: model.savedUnit == nil
          ? "Your energy unit couldn't be read. Close Settings and open it again." : nil,
        problem: form.unitProblem)
      SettingsCard(
        heading: "Privacy", title: "Require Face ID",
        isOn: Binding(
          get: { @MainActor in keeper.lock.isOn },
          set: { @MainActor isOn in form.setRequired(isOn, with: keeper) }),
        isWaiting: form.isBusy || keeper.isChecking,
        note: "Asks for Face ID or your passcode when you open the app.",
        problem: form.lockProblem)
    }
  }
}
