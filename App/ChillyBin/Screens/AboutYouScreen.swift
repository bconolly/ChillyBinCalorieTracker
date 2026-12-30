import SwiftUI
import Tracking

struct AboutYouScreen: View {
  private enum Wheel { case age, height, weight }

  let model: GoalModel
  @State private var draft = AboutYou()
  @State private var open: Wheel?
  @State private var saving = Saving()

  var body: some View {
    Form {
      Section {
        ageRows
        heightRows
        menuRow("Gender", $draft.gender, Gender.allCases, \.words)
        weightRows
        menuRow("Activity", $draft.activity, ActivityLevel.allCases, \.words)
      } header: {
        ScreenTitle(title: "About you").textCase(nil)
      } footer: {
        VStack(alignment: .leading, spacing: 8) {
          Text("Used to suggest your daily figure.")
            .foregroundStyle(Theme.Pair.mute.text.color)
          if saving.failed {
            Text("That didn't save. Your choices are still here, so try Continue again.")
              .foregroundStyle(Theme.Pair.body.text.color)
          }
        }
        // The smallest size the app uses, as a footer's own is smaller.
        .font(.subheadline)
      }
    }
    .scrollContentBackground(.hidden)
    .footer("Continue", isEnabled: draft.profile != nil && !saving.isRunning, action: save)
    .disabled(saving.isRunning)
  }

  @ViewBuilder private var ageRows: some View {
    wheelRow("Age", draft.age.map { "\($0)" } ?? "Choose", .age)
    if open == .age {
      // Resting before the youngest, so that it is the first age on the wheel.
      UnsetWheel(
        label: "Age", selection: $draft.age, range: AboutYou.ages,
        restingAt: AboutYou.ages.lowerBound, words: { "\($0)" })
    }
  }

  @ViewBuilder private var heightRows: some View {
    let chosen = draft.centimetres.map(Self.height)
    wheelRow("Height", chosen ?? "Choose", .height)
    if open == .height {
      UnsetWheel(
        label: "Height", selection: $draft.centimetres, range: AboutYou.heights,
        restingAt: Rules.heightWheelStart, words: Self.height)
    }
  }

  @ViewBuilder private var weightRows: some View {
    wheelRow("Weight now", draft.weightPick.weight?.text ?? "Choose", .weight)
    if open == .weight {
      WeightWheels(pick: $draft.weightPick, restingAt: Rules.weightWheelStart)
    }
  }

  private func wheelRow(_ label: String, _ value: String, _ wheel: Wheel) -> some View {
    WheelRow(label: label, value: value) { open = open == wheel ? nil : wheel }
  }

  private func menuRow<Choice: Hashable>(
    _ label: String, _ selection: Binding<Choice?>, _ choices: [Choice],
    _ words: KeyPath<Choice, String>
  ) -> some View {
    let chosen = selection.wrappedValue?[keyPath: words]
    return Menu {
      Picker(label, selection: selection) {
        ForEach(choices, id: \.self) { Text($0[keyPath: words]).tag(Choice?.some($0)) }
      }
    } label: {
      DetailRow(label: label, value: chosen ?? "Choose", canPick: true)
    }
    .accessibilityLabel(DetailRow.spoken(label, chosen ?? "Choose"))
  }

  nonisolated private static func height(_ centimetres: Int) -> String {
    Height(centimetres: Double(centimetres))?.text ?? ""
  }

  private func save() {
    guard let profile = draft.profile else { return }
    saving.start { try await model.save(profile) }
  }
}

extension Gender {
  var words: String {
    switch self {
    case .male: "Male"
    case .female: "Female"
    case .preferNotToSay: "Prefer not to say"
    }
  }
}

extension ActivityLevel {
  /// NHMRC's descriptions.
  var words: String {
    switch self {
    case .mostlySitting: "Mostly sitting"
    case .someWalkingAndStanding: "Some walking and standing"
    case .mostlyOnFoot: "Mostly on foot"
    case .heavyWorkOrVeryActive: "Heavy work or very active"
    }
  }
}
