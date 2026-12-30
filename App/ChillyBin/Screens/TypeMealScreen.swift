import SwiftUI
import Tracking

/// How to log a meal. Typing is the only way there is so far.
struct LogMealSheet: View {
  let model: TodayModel
  @State private var isTyping = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Group {
        if isTyping {
          TypeMealScreen(model: model, onSaved: { dismiss() })
        } else {
          Color.clear
            .footer("Type it in") { isTyping = true }
            .navigationTitle("Log a meal")
        }
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .themed()
    }
  }
}

struct TypeMealScreen: View {
  private enum Field { case name, calories }

  let model: TodayModel
  let onSaved: () -> Void
  @State private var typed = TypedMeal()
  @State private var problems: TypedMeal.Problems?
  @State private var saveFailed = false
  @State private var isSaving = false
  @FocusState private var focus: Field?
  @ScaledMetric private var labelWidth: CGFloat = 84
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        VStack(spacing: 0) {
          row("Name", $typed.name, .name, problems?.name.map(Self.words))
          Divider().overlay(Theme.line.color)
          row("Calories", $typed.calories, .calories, problems?.calories.map(Self.words))
        }
        .padding(.leading, 16)
        .card()
        if saveFailed {
          Text("That didn't save. What you typed is still here, so try Save meal again.")
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.body.text.color)
            .padding(.horizontal, 16)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
    }
    .navigationTitle("Type it in")
    .footer("Save meal", action: save)
    .disabled(isSaving)
    .onAppear { focus = .name }
  }

  private func row(
    _ label: String, _ text: Binding<String>, _ field: Field, _ problem: String?
  ) -> some View {
    // The label goes above its field when the text is very large.
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(spacing: 10))
    return VStack(alignment: .leading, spacing: 0) {
      layout {
        Text(label)
          .frame(minWidth: labelWidth, alignment: .leading)
          .accessibilityHidden(true)
        TextField("", text: text)
          .accessibilityLabel(label)
          .accessibilityHint(problem ?? "")
          .keyboardType(field == .calories ? .numberPad : .default)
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

  private func save() {
    saveFailed = false
    let meal: Meal
    do throws(TypedMeal.Problems) {
      meal = try typed.meal(clock: model.clock)
      problems = nil
    } catch {
      problems = error
      let said = [error.name.map(Self.words), error.calories.map(Self.words)]
      AccessibilityNotification.Announcement(said.compactMap { $0 }.joined(separator: " ")).post()
      return
    }
    // Set before the task starts, so that a second tap finds the button off.
    isSaving = true
    Task {
      do {
        try await model.save(meal)
        onSaved()
      } catch {
        saveFailed = true
        isSaving = false
      }
    }
  }

  nonisolated private static func words(_ refusal: Meal.Refusal) -> String {
    switch refusal {
    case .noName: "Enter a name."
    case .nameTooLong: "Use \(Meal.longestName) characters or fewer."
    case .nameNotPlain: "Use plain text in the name."
    case .tooMuchEnergy: words(.notAllowed)
    case .noTime: "Check the date and time on your iPhone."
    }
  }

  nonisolated private static func words(_ problem: TypedMeal.CaloriesProblem) -> String {
    switch problem {
    case .missing: "Enter the calories."
    case .notAllowed: "Use a whole number from 0 to \(Energy.mostPerMeal.caloriesText)."
    }
  }
}
