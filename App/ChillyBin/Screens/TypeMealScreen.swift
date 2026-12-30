import SwiftUI
import Tracking

/// How to log a meal. Typing is the only way there is so far.
struct LogMealSheet: View {
  let model: TodayModel
  @State private var isTyping = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    CancellableSheet {
      if isTyping {
        TypeMealScreen(model: model, onSaved: { dismiss() })
      } else {
        Color.clear
          .footer("Type it in") { isTyping = true }
          .navigationTitle("Log a meal")
      }
    }
  }
}

struct TypeMealScreen: View {
  let model: TodayModel
  let onSaved: () -> Void
  @State private var typed: TypedMeal
  @State private var saving = Saving()

  init(model: TodayModel, onSaved: @escaping () -> Void) {
    self.model = model
    self.onSaved = onSaved
    _typed = State(initialValue: TypedMeal(unit: model.unit))
  }

  var body: some View {
    MealForm(
      typed: $typed, saveTitle: "Save meal", saving: saving, focusesName: true,
      check: { () throws(TypedMeal.Problems) in try typed.meal(clock: model.clock) },
      save: { meal in
        try await model.save(meal)
        onSaved()
      }
    ) {}
    .navigationTitle("Type it in")
  }
}

/// The fields of a meal and the button that saves them, for a new meal and a saved one.
struct MealForm<Extra: View>: View {
  private enum Field { case name, energy }

  @Binding var typed: TypedMeal
  let saveTitle: String
  let saving: Saving
  var focusesName = false
  /// Said in place of the failed save, when what failed was something else.
  var otherFailure: String?
  /// The meal as the form has it, or what is wrong with it.
  let check: @MainActor () throws(TypedMeal.Problems) -> Meal
  let save: @MainActor (Meal) async throws -> Void
  /// What follows the fields.
  @ViewBuilder let extra: Extra
  @State private var problems: TypedMeal.Problems?
  @FocusState private var focus: Field?
  @ScaledMetric private var labelWidth: CGFloat = 84
  @Environment(\.dynamicTypeSize) private var typeSize

  private var nameProblem: String? {
    problems?.name.map { Self.words($0, in: typed.unit) }
  }

  private var energyProblem: String? {
    problems?.energy.map { Self.words($0, in: typed.unit) }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(spacing: 0) {
          row("Name", $typed.name, .name, nameProblem)
          Divider().overlay(Theme.line.color)
          row(typed.unit.name, $typed.energy, .energy, energyProblem)
        }
        .padding(.leading, 16)
        .card()
        if saving.failed {
          Text(
            otherFailure
              ?? "That didn't save. What you typed is still here, so try \(saveTitle) again."
          )
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.body.text.color)
          .padding(.horizontal, 16)
        }
        extra
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
    }
    .footer(saveTitle, action: submit)
    .disabled(saving.isRunning)
    .onAppear { if focusesName { focus = .name } }
  }

  private func row(
    _ label: String, _ text: Binding<String>, _ field: Field, _ problem: String?
  ) -> some View {
    let layout = typeSize.rowLayout
    return VStack(alignment: .leading, spacing: 0) {
      layout {
        Text(label)
          .frame(minWidth: labelWidth, alignment: .leading)
          .accessibilityHidden(true)
        TextField("", text: text)
          .accessibilityLabel(label)
          .accessibilityHint(problem ?? "")
          .keyboardType(field == .energy ? .numberPad : .default)
          .focused($focus, equals: field)
          .frame(minHeight: 52)
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .contentShape(.rect)
      .onTapGesture { focus = field }
      if let problem {
        Text(problem)
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.problem.text.color)
          .padding(.bottom, 8)
      }
    }
    .padding(.trailing, 12)
  }

  private func submit() {
    saving.clear()
    let meal: Meal
    do throws(TypedMeal.Problems) {
      meal = try check()
      problems = nil
    } catch {
      problems = error
      let said = [nameProblem, energyProblem]
      AccessibilityNotification.Announcement(said.compactMap { $0 }.joined(separator: " ")).post()
      return
    }
    saving.start { try await save(meal) }
  }

  nonisolated private static func words(_ refusal: Meal.Refusal, in unit: EnergyUnit) -> String {
    switch refusal {
    case .noName: "Enter a name."
    case .nameTooLong: "Use \(Meal.longestName) characters or fewer."
    case .nameNotPlain: "Use plain text in the name."
    case .tooMuchEnergy: words(.notAllowed, in: unit)
    case .noTime: "Check the date and time on your iPhone."
    }
  }

  nonisolated private static func words(
    _ problem: TypedMeal.EnergyProblem, in unit: EnergyUnit
  ) -> String {
    switch problem {
    case .missing: "Enter the \(unit.name.lowercased())."
    case .notAllowed:
      "Use a whole number from 0 to \(Energy.mostPerMeal.figureText(in: unit))."
    }
  }
}
