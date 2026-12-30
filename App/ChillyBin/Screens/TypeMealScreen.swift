import SwiftUI
import Tracking

/// How to log a meal: from the food list, or typed.
struct LogMealSheet: View {
  private enum Way: Equatable {
    case choosing, finding
    case typing(name: String)
  }

  let model: TodayModel
  let library: FoodLibrary
  @State private var way = Way.choosing
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    CancellableSheet {
      switch way {
      case .choosing:
        choices
      case .finding:
        FindFoodScreen(
          model: model, library: library, typeIt: { way = .typing(name: $0) },
          onSaved: { dismiss() })
      case .typing(let name):
        TypeMealScreen(model: model, name: name, onSaved: { dismiss() })
      }
    }
  }

  private var choices: some View {
    Color.clear
      .footer("Find a food") { way = .finding }
      // Put on after the main button, so that it sits below it.
      .safeAreaInset(edge: .bottom, spacing: 0) {
        Button {
          way = .typing(name: "")
        } label: {
          Text("Type it in")
            .font(.headline)
            .foregroundStyle(Theme.Pair.link.text.color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
      }
      .navigationTitle("Log a meal")
  }
}

struct TypeMealScreen: View {
  let model: TodayModel
  let onSaved: () -> Void
  @State private var typed: TypedMeal
  @State private var saving = Saving()

  init(model: TodayModel, name: String = "", onSaved: @escaping () -> Void) {
    self.model = model
    self.onSaved = onSaved
    var typed = TypedMeal(unit: model.unit)
    typed.name = name
    _typed = State(initialValue: typed)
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
    Page {
      CardRows {
        row("Name", $typed.name, .name, nameProblem)
        row(typed.unit.name, $typed.energy, .energy, energyProblem)
      }
      if saving.failed {
        CardNotes {
          Text(
            otherFailure
              ?? "That didn't save. What you typed is still here, so try \(saveTitle) again."
          )
          .foregroundStyle(Theme.Pair.body.text.color)
        }
      }
      extra
    }
    .footer(saveTitle, action: submit)
    .disabled(saving.isRunning)
    // A name filled in already leaves the energy to type.
    .onAppear { if focusesName { focus = typed.name.isEmpty ? .name : .energy } }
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
        // A long name wraps, so that all of it can be read.
        TextField("", text: text, axis: field == .name ? .vertical : .horizontal)
          .onChange(of: text.wrappedValue) { _, new in
            // Return in a field of several lines starts a new one, which no name can hold.
            guard field == .name, new.contains(where: \.isNewline) else { return }
            text.wrappedValue = new.split(whereSeparator: \.isNewline).joined(separator: " ")
            focus = .energy
          }
          .submitLabel(.next)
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
