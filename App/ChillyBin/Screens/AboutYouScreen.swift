import SwiftUI
import Tracking

struct AboutYouScreen: View {
  private enum Wheel { case age, height, weight }

  private let model: GoalModel
  private let isInTab: Bool
  private let leadsToGoal: Bool
  private let onSaved: @MainActor () -> Void
  @State private var draft: AboutYou
  @State private var open: Wheel?
  @State private var saving = Saving()

  /// `saved` fills in details given before. `leadsToGoal` is false when there is a goal
  /// already, so that saving goes back to it.
  init(
    model: GoalModel, saved: Profile? = nil, leadsToGoal: Bool = true,
    onSaved: @escaping @MainActor () -> Void = {}
  ) {
    self.model = model
    // A sheet is only ever opened on saved details.
    isInTab = saved == nil
    self.leadsToGoal = leadsToGoal
    self.onSaved = onSaved
    _draft = State(initialValue: saved.map { AboutYou($0) } ?? AboutYou())
  }

  /// Without a gender there is no suggestion to see.
  private var saveTitle: String {
    if !leadsToGoal { return "Save" }
    return draft.gender == .preferNotToSay ? "Continue" : "See suggestion"
  }

  var body: some View {
    Page {
      ScreenTitle(title: "About you")
      VStack(alignment: .leading, spacing: 6) {
        CardRows {
          ageRows
          heightRows
          menuRow("Gender", $draft.gender, Gender.allCases, \.words)
          weightRows
          menuRow("Activity", $draft.activity, ActivityLevel.allCases, \.words, detail: \.detail)
        }
        CardNotes {
          Text("Used to suggest your daily figure.")
          if saving.failed {
            Text("That didn't save. Your choices are still here, so try \(saveTitle) again.")
              .foregroundStyle(Theme.Pair.body.text.color)
          }
        }
      }
      if isInTab {
        SettingsCard(model: model)
      }
    }
    .footer(saveTitle, isEnabled: draft.profile != nil && !saving.isRunning, action: save)
    .disabled(saving.isRunning)
  }

  @ViewBuilder private var ageRows: some View {
    wheelRow("Age", draft.age.map { "\($0)" } ?? "Choose", .age)
    if open == .age {
      // Resting before the youngest, so that it is the first age on the wheel.
      UnsetWheel(
        label: "Age", selection: $draft.age, range: AboutYou.ages,
        restingAt: AboutYou.ages.lowerBound, words: { "\($0)" }
      )
      .centredOnCard()
    }
  }

  @ViewBuilder private var heightRows: some View {
    let chosen = draft.centimetres.map(Self.height)
    wheelRow("Height", chosen ?? "Choose", .height)
    if open == .height {
      UnsetWheel(
        label: "Height", selection: $draft.centimetres, range: AboutYou.heights,
        restingAt: Rules.heightWheelStart, words: Self.height
      )
      .centredOnCard()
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

  /// Toggles rather than a Picker: a menu shows a control's second line of text as its subtitle,
  /// and a chosen one keeps the tick.
  private func menuRow<Choice: Hashable & Sendable>(
    _ label: String, _ selection: Binding<Choice?>, _ choices: [Choice],
    _ words: KeyPath<Choice, String>, detail: KeyPath<Choice, String>? = nil
  ) -> some View {
    let chosen = selection.wrappedValue?[keyPath: words]
    return Menu {
      ForEach(choices, id: \.self) { choice in
        // Tapping the ticked choice leaves it chosen.
        let isChosen = Binding(
          get: { selection.wrappedValue == choice }, set: { _ in selection.wrappedValue = choice })
        let name = choice[keyPath: words]
        let subtitle = detail.map { choice[keyPath: $0] }
        Toggle(isOn: isChosen) {
          Text(name)
          if let subtitle { Text(subtitle) }
        }
        .accessibilityLabel(subtitle.map { DetailRow.spoken(name, $0) } ?? name)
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
    saving.start {
      try await model.save(profile)
      onSaved()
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
  var words: String {
    switch self {
    case .mostlySitting: "Light"
    case .someWalkingAndStanding: "Moderate"
    case .mostlyOnFoot: "Active"
    case .heavyWorkOrVeryActive: "Very active"
    }
  }

  /// Based on NHMRC's descriptions.
  var detail: String {
    switch self {
    case .mostlySitting: "Mostly sitting"
    case .someWalkingAndStanding: "Some walking and standing"
    case .mostlyOnFoot: "Mostly on foot"
    case .heavyWorkOrVeryActive: "Heavy work or lots of sport"
    }
  }
}
