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

  var body: some View {
    Form {
      weightSection
      targetSection
      // The first thing to go when larger text needs the room.
      if typeSize < .xxLarge {
        SprigView()
          .frame(maxWidth: .infinity)
          .frame(height: 130)
          .accessibilityHidden(true)
          .listRowBackground(Color.clear)
      }
    }
    .scrollContentBackground(.hidden)
    .footer("Save goal", isEnabled: draft.plan != nil && !saving.isRunning, action: save)
    .disabled(saving.isRunning)
    .alert("Daily energy in Cal", isPresented: $isTyping) {
      TextField("Cal", text: $typed).keyboardType(.numberPad)
      Button("Cancel", role: .cancel) {}
      // Left empty, the target stays as it was.
      Button("OK") { isMistyped = !typed.isEmpty && !draft.type(typed, in: .calories) }
    }
  }

  private var weightSection: some View {
    Section {
      // Said before a first goal is saved.
      if draft.current == nil {
        Text("Pregnant, breastfeeding or have a health condition? See your doctor first.")
          .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      }
      WheelRow(label: "Goal weight", value: draft.pick.weight?.text ?? "Choose") {
        isPicking.toggle()
      }
      if isPicking {
        WeightWheels(pick: $draft.pick, restingAt: Int(draft.profile.weight.kilograms))
      }
    } header: {
      VStack(alignment: .leading, spacing: 8) {
        if let back {
          Button("About you", systemImage: "chevron.left", action: back)
            .font(.body)
            .foregroundStyle(Theme.Pair.link.text.color)
            .frame(minHeight: 44)
        }
        ScreenTitle(title: "Your goal")
      }
      .textCase(nil)
    } footer: {
      notes {
        if let refusal = draft.refusal, refusal.isAboutWeight {
          Text(refusal.words).foregroundStyle(Theme.Pair.body.text.color)
        } else if let difference = draft.difference {
          Text(difference)
        }
      }
    }
  }

  private var targetSection: some View {
    Section {
      typeSize.rowLayout {
        figure
        HStack(spacing: 12) {
          stepButton("Lower", "minus", -1, isEnabled: draft.canLower)
          stepButton("Raise", "plus", 1, isEnabled: draft.canRaise)
        }
      }
      // Without it a tap anywhere on the row would press every button in it.
      .buttonStyle(.borderless)
    } header: {
      Text(isSuggested ? "Suggested daily energy" : "Daily energy")
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.mute.text.color)
        .textCase(nil)
    } footer: {
      notes {
        targetNotes
        if saving.failed {
          Text("That didn't save. Your choices are still here, so try Save goal again.")
            .foregroundStyle(Theme.Pair.body.text.color)
        }
      }
    }
  }

  private var figure: some View {
    let value = draft.target.map { "\($0.figureText(in: .calories)) Cal" }
    return Button {
      typed = ""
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
    .accessibilityLabel(DetailRow.spoken("Daily energy", value ?? "not set"))
    .accessibilityHint("Type a figure")
  }

  private func stepButton(_ verb: String, _ image: String, _ steps: Int, isEnabled: Bool)
    -> some View
  {
    Button {
      isMistyped = false
      draft.step(steps, in: .calories)
    } label: {
      Image(systemName: image).frame(width: 44, height: 44).contentShape(.rect)
    }
    .accessibilityLabel("\(verb) daily energy by \(Rules.targetStep(in: .calories)) Cal")
    .disabled(!isEnabled)
  }

  @ViewBuilder private var targetNotes: some View {
    let lowest = Rules.lowestTarget.figureText(in: .calories)
    if isMistyped {
      Text("Use a whole number from \(lowest) to \(Rules.highestTarget.figureText(in: .calories)).")
        .foregroundStyle(Theme.Pair.body.text.color)
    }
    if let refusal = draft.refusal, !refusal.isAboutWeight {
      Text(refusal.words).foregroundStyle(Theme.Pair.body.text.color)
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
        "The suggestion is \(suggestion.target.figureText(in: .calories)) Cal, from a published formula. "
          + "It is not medical advice.")
    } else if draft.profile.gender == .preferNotToSay {
      Text("No figure is suggested without a gender. Type one of at least \(lowest) Cal.")
    } else if draft.isGoalMet {
      Text("Nothing is suggested at or past your goal weight. Choose a new one, or set a figure.")
    }
  }

  /// The text under a card, at the smallest size the app uses, as a footer's own is smaller.
  private func notes(@ViewBuilder _ content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 8, content: content)
      .font(.subheadline)
      .foregroundStyle(Theme.Pair.mute.text.color)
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

  var words: String {
    switch self {
    case .sameAsWeightNow: "Choose a weight that differs from your weight now."
    // BMI is a poor guide for some people, so this calls no weight or person unhealthy.
    case .belowBMIRange:
      "The app can't set this goal weight for your height. Please talk to a doctor."
    case .targetTooLow:
      "The lowest daily energy the app can save is \(Rules.lowestTarget.figureText(in: .calories)) Cal."
    case .targetTooHigh: "Use \(Rules.highestTarget.figureText(in: .calories)) Cal or less."
    }
  }
}
