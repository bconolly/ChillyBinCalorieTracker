import SwiftUI
import Tracking

/// "Your goal": a goal weight and a daily energy target. What it shows is worked out by `GoalDraft`.
struct GoalSetupScreen: View {
  private let model: GoalModel
  /// Goes back to "About you", where there is no sheet to close instead.
  private let back: (@MainActor () -> Void)?
  private let onSaved: @MainActor () -> Void
  @State private var draft: GoalDraft
  @State private var isPicking = false
  @State private var saving = Saving()
  @State private var isTyping = false
  @State private var typed = ""
  /// Fixed when the box opens, so that what is typed is never read as the other unit.
  @State private var typedUnit = EnergyUnit.calories
  @State private var isMistyped = false
  @Environment(\.dynamicTypeSize) private var typeSize

  init(
    model: GoalModel, details: GoalDetails, back: (@MainActor () -> Void)? = nil,
    onSaved: @escaping @MainActor () -> Void = {}
  ) {
    self.model = model
    self.back = back
    self.onSaved = onSaved
    _draft = State(initialValue: GoalDraft(profile: details.saved.profile, current: details.plan))
  }

  /// The suggestion is what is shown, so it may be called one.
  private var isSuggested: Bool {
    draft.target != nil && draft.target == draft.suggestion?.target
  }

  private var unit: EnergyUnit { model.unit }

  var body: some View {
    Page {
      header
      weightSection
      targetSection
      // Left out whole while a wheel is open, as an empty reader would still take room.
      if !isPicking {
        sprig
      }
    } below: {
      // Under Sprig, so that the goal and Sprig have the screen. Not in a sheet, as the Goal tab
      // behind it has the switches.
      if back != nil {
        SettingsCard(model: model)
      }
    }
    .footer("Save goal", isEnabled: draft.plan != nil && !saving.isRunning, action: save)
    .disabled(saving.isRunning)
    .alert("Daily energy in \(typedUnit.symbol)", isPresented: $isTyping) {
      TextField(typedUnit.symbol, text: $typed).keyboardType(.numberPad)
      Button("Cancel", role: .cancel) {}
      // Left empty, the target stays as it was.
      Button("OK") { isMistyped = !typed.isEmpty && !draft.type(typed, in: typedUnit) }
    }
  }

  /// Sprig in the room left on the screen, whole or not at all: the first thing to go when
  /// larger text needs the room. A reader takes only what is left, where the drawing
  /// would ask for a height to match its width and be cut off.
  private var sprig: some View {
    GeometryReader { room in
      if room.size.height >= 90 {
        SprigView()
          .frame(maxHeight: 180)
          .padding(12)
          .frame(width: room.size.width, height: room.size.height)
      }
    }
    .accessibilityHidden(true)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let back {
        Button(action: back) {
          Label("About you", systemImage: "chevron.left")
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .font(.body)
        .foregroundStyle(Theme.Pair.link.text.color)
      }
      ScreenTitle(title: "Your goal")
    }
  }

  private var weightSection: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardRows {
        // Said before a first goal is saved.
        if draft.current == nil {
          Text("Pregnant, breastfeeding or have a health condition? See your doctor first.")
            .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
            .cardRow()
        }
        WheelRow(label: "Goal weight", value: draft.pick.weight?.text ?? "Choose") {
          isPicking.toggle()
        }
        if isPicking {
          WeightWheels(pick: $draft.pick, restingAt: Int(draft.profile.weight.kilograms))
        }
      }
      CardNotes {
        if let refusal = draft.refusal, refusal.isAboutWeight {
          Text(refusal.words(in: unit)).foregroundStyle(Theme.Pair.body.text.color)
        } else if let difference = draft.difference {
          Text(difference)
        }
      }
    }
  }

  private var targetSection: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardNotes {
        Text(isSuggested ? "Suggested daily energy" : "Daily energy")
      }
      CardRows {
        typeSize.rowLayout {
          figure
          stepControl
        }
        .cardRow()
      }
      CardNotes {
        targetNotes
        if saving.failed {
          Text("That didn't save. Your choices are still here, so try Save goal again.")
            .foregroundStyle(Theme.Pair.body.text.color)
        }
      }
    }
  }

  /// Minus and plus in one grey control, as in the mockup. `Stepper` is too short to tap.
  private var stepControl: some View {
    HStack(spacing: 0) {
      stepButton("Lower", "minus", -1, isEnabled: draft.canLower)
      stepButton("Raise", "plus", 1, isEnabled: draft.canRaise)
    }
    // Without it a tap anywhere on the row would press both.
    .buttonStyle(.plain)
    .foregroundStyle(Theme.Pair.body.text.color)
    .background {
      RoundedRectangle(cornerRadius: 8).fill(Theme.surface.color).padding(.vertical, 5)
    }
    .overlay {
      Rectangle().fill(Theme.Pair.mute.text.color).frame(width: 1).padding(.vertical, 13)
    }
  }

  private var figure: some View {
    let value = draft.target?.text(in: unit)
    return Button {
      typed = ""
      typedUnit = unit
      isTyping = true
    } label: {
      VStack(alignment: .leading, spacing: 0) {
        if let value {
          Text(value)
            .font(.largeTitle.bold())
            .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        }
        Text("Type a figure")
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.linkOnCard.text.color)
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .contentShape(.rect)
    }
    .accessibilityLabel(
      DetailRow.spoken("Daily energy", draft.target?.spoken(in: unit) ?? "not set")
    )
    .accessibilityHint("Type a figure")
  }

  private func stepButton(_ verb: String, _ image: String, _ steps: Int, isEnabled: Bool)
    -> some View
  {
    Button {
      isMistyped = false
      draft.step(steps, in: unit)
    } label: {
      Image(systemName: image)
        .frame(width: 47, height: 44)
        .contentShape(.rect)
        .opacity(isEnabled ? 1 : 0.35)
    }
    .accessibilityLabel(
      "\(verb) daily energy by \(Rules.targetStep(in: unit)) \(unit.name.lowercased())"
    )
    .disabled(!isEnabled)
  }

  @ViewBuilder private var targetNotes: some View {
    let lowest = Rules.lowestTarget.figureText(in: unit)
    if isMistyped {
      Text("Use a whole number from \(lowest) to \(Rules.highestTarget.figureText(in: unit)).")
        .foregroundStyle(Theme.Pair.body.text.color)
    }
    if let refusal = draft.refusal, !refusal.isAboutWeight {
      Text(refusal.words(in: unit)).foregroundStyle(Theme.Pair.body.text.color)
    }
    if draft.isAtRaisedMinimum {
      Text(
        draft.direction == .lose
          ? "This is the lowest the app allows. It may not lead to weight loss, so ask a doctor."
          : "This is the lowest the app allows. Ask a doctor what suits you."
      )
      .foregroundStyle(Theme.Pair.body.text.color)
    }
    if isSuggested {
      Text("A suggestion from a published formula, not medical advice. Change it if you like.")
    } else if let suggestion = draft.suggestion {
      Text(
        "The suggestion is \(suggestion.target.text(in: unit)), from a published formula. "
          + "It is not medical advice.")
    } else if draft.profile.gender == .preferNotToSay {
      Text(
        "No figure is suggested without a gender. Type one of at least \(lowest) \(unit.symbol).")
    } else if draft.isGoalMet {
      Text("Nothing is suggested at or past your goal weight. Choose a new one, or set a figure.")
    }
  }

  private func save() {
    guard let plan = draft.plan else { return }
    saving.start {
      try await model.save(plan)
      onSaved()
    }
  }
}

extension GoalPlan.Refusal {
  /// Whether it is the goal weight that has to change.
  var isAboutWeight: Bool {
    switch self {
    case .sameAsWeightNow, .belowBMIRange: true
    case .targetTooLow, .targetTooHigh: false
    }
  }

  func words(in unit: EnergyUnit) -> String {
    switch self {
    case .sameAsWeightNow: "Choose a weight that differs from your weight now."
    // BMI is a poor guide for some people, so this calls no weight or person unhealthy.
    case .belowBMIRange:
      "The app can't set this goal weight for your height. Please talk to a doctor."
    case .targetTooLow:
      "The lowest daily energy the app can save is \(Rules.lowestTarget.text(in: unit))."
    case .targetTooHigh: "Use \(Rules.highestTarget.text(in: unit)) or less."
    }
  }
}
