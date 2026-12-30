import SwiftUI
import Tracking

struct AboutYouScreen: View {
  private enum Wheel { case age, height, weight }

  let model: GoalModel
  @State private var draft = AboutYou()
  @State private var open: Wheel?
  @State private var saveFailed = false
  @State private var isSaving = false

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
          if saveFailed {
            Text("That didn't save. Your choices are still here, so try Continue again.")
              .foregroundStyle(Theme.Pair.body.text.color)
          }
        }
        // The smallest size the app uses, as a footer's own is smaller.
        .font(.subheadline)
      }
    }
    .scrollContentBackground(.hidden)
    .footer("Continue", isEnabled: draft.profile != nil && !isSaving, action: save)
    .disabled(isSaving)
  }

  @ViewBuilder private var ageRows: some View {
    wheelRow("Age", draft.age.map { "\($0)" } ?? "Choose", .age)
    if open == .age {
      // Resting before the youngest, so that it is the first age on the wheel.
      unsetWheel(
        "Age", $draft.age, AboutYou.ages, restingAt: AboutYou.ages.lowerBound,
        words: { "\($0)" })
    }
  }

  @ViewBuilder private var heightRows: some View {
    let chosen = draft.centimetres.map(Self.height)
    wheelRow("Height", chosen ?? "Choose", .height)
    if open == .height {
      unsetWheel(
        "Height", $draft.centimetres, AboutYou.heights, restingAt: Rules.heightWheelStart,
        words: Self.height)
    }
  }

  @ViewBuilder private var weightRows: some View {
    wheelRow("Weight now", draft.weight?.text ?? "Choose", .weight)
    if open == .weight {
      HStack(spacing: 0) {
        unsetWheel(
          "Kilograms", $draft.kilograms, AboutYou.weights, restingAt: Rules.weightWheelStart,
          words: { "\($0)" }
        )
        .clipped()
        Picker("Tenths of a kilogram", selection: $draft.tenth) {
          ForEach(draft.tenths, id: \.self) { Text(".\($0) kg").tag($0) }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .clipped()
        .disabled(draft.kilograms == nil)
      }
    }
  }

  private func wheelRow(_ label: String, _ value: String, _ wheel: Wheel) -> some View {
    Button {
      open = open == wheel ? nil : wheel
    } label: {
      DetailRow(label: label, value: value, canPick: true)
    }
    .accessibilityLabel(DetailRow.spoken(label, value))
  }

  /// A wheel that rests on "Choose" until a figure is picked, part way along so that usual
  /// figures are near.
  private func unsetWheel(
    _ label: String, _ selection: Binding<Int?>, _ range: ClosedRange<Int>,
    restingAt start: Int, words: @escaping (Int) -> String
  ) -> some View {
    Picker(label, selection: selection) {
      ForEach(range.lowerBound..<start, id: \.self) { Text(words($0)).tag(Int?.some($0)) }
      Text("Choose").tag(Int?.none)
      ForEach(start...range.upperBound, id: \.self) { Text(words($0)).tag(Int?.some($0)) }
    }
    .pickerStyle(.wheel)
    .labelsHidden()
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
    saveFailed = false
    // Set before the task starts, so that a second tap finds the button off.
    isSaving = true
    Task {
      do {
        try await model.save(profile)
      } catch {
        saveFailed = true
        isSaving = false
      }
    }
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
