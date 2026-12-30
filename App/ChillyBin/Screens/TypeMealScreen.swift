import SwiftUI
import Tracking

struct TypeMealScreen: View {
  let taker: FoodTaker
  @State private var typed: TypedMeal
  @State private var saving = Saving()

  init(taker: FoodTaker, name: String = "") {
    self.taker = taker
    var typed = TypedMeal(unit: taker.model.unit)
    typed.name = name
    _typed = State(initialValue: typed)
  }

  var body: some View {
    FoodForm(
      taker: taker, typed: $typed, saving: saving, focusesName: true,
      check: { () throws(TypedMeal.Problems) in try typed.food() }
    )
    .navigationTitle("Type it in")
  }
}

/// A meal of one food logged before, filled in to be checked and logged again. Nothing is stored
/// until it is saved.
struct LogAgainScreen: View {
  let taker: FoodTaker
  private let old: MealFood
  @State private var typed: TypedMeal
  @State private var saving = Saving()

  init(taker: FoodTaker, food: MealFood) {
    self.taker = taker
    old = food
    _typed = State(initialValue: TypedMeal(filledWith: food, unit: taker.model.unit))
  }

  var body: some View {
    FoodForm(
      taker: taker, typed: $typed, saving: saving, heading: old.name,
      check: { () throws(TypedMeal.Problems) in try typed.food(over: old) }
    )
    .navigationTitle("Log again")
  }
}

/// The form for one food, which is saved as a meal or listed in "Your meal".
private struct FoodForm: View {
  let taker: FoodTaker
  @Binding var typed: TypedMeal
  let saving: Saving
  var focusesName = false
  var heading: String?
  let check: @MainActor () throws(TypedMeal.Problems) -> MealFood
  @State private var refusal: String?

  var body: some View {
    MealForm(
      typed: $typed, saveTitle: taker.saveTitle, saving: saving, focusesName: focusesName,
      heading: heading, refusal: refusal, check: check,
      save: { submit($0, taker.take) },
      addAnother: addAnother
    ) {
      if taker.isFirst {
        CardRows { MealTypeRow(type: taker.builder.type) }
      }
    }
    .heldWhile(saving.isRunning)
    .themed()
  }

  private var addAnother: (@MainActor (MealFood) -> Void)? {
    guard taker.isFirst else { return nil }
    return { submit($0, taker.list) }
  }

  private func submit(
    _ food: MealFood, _ use: @MainActor ([MealFood], Saving) throws(Meal.FoodsRefusal) -> Void
  ) {
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in try use([food], saving) }
  }
}

/// The fields of a food or meal and the button that takes them, for a new one and a saved one.
struct MealForm<Made, Extra: View>: View {
  private enum Field { case name, energy }

  @Binding var typed: TypedMeal
  let saveTitle: String
  let saving: Saving
  var focusesName = false
  /// A name to show in full above the fields, which keep it on one line.
  var heading: String?
  /// Said in place of the failed save, when what failed was something else.
  var otherFailure: String?
  /// Why what was typed could not be taken into the meal.
  var refusal: String?
  /// What the form has, or what is wrong with it.
  let check: @MainActor () throws(TypedMeal.Problems) -> Made
  let save: @MainActor (Made) -> Void
  /// Given where another food can be added after this one.
  var addAnother: (@MainActor (Made) -> Void)?
  /// What follows the fields.
  @ViewBuilder let extra: Extra
  @State private var problems: TypedMeal.Problems?
  @FocusState private var focus: Field?
  @ScaledMetric private var labelWidth: CGFloat = 84
  @Environment(\.dynamicTypeSize) private var typeSize

  private var nameProblem: String? {
    problems?.name.map { $0.words(in: typed.unit) }
  }

  private var energyProblem: String? {
    problems?.energy.map { $0.words(in: typed.unit) }
  }

  private var another: (@MainActor () -> Void)? {
    guard let addAnother else { return nil }
    return { submit(addAnother) }
  }

  var body: some View {
    Page {
      if let heading { NameHeading(name: heading) }
      CardRows {
        row("Name", $typed.name, .name, nameProblem)
        row(typed.unit.name, $typed.energy, .energy, energyProblem)
      }
      let failed =
        saving.failed
        ? otherFailure
          ?? "That didn't save. What you typed is still here, so try \(saveTitle) again." : nil
      if let words = refusal ?? failed {
        CardNotes {
          Text(words)
            .foregroundStyle(Theme.Pair.body.text.color)
        }
      }
      extra
    }
    .footer(saveTitle, addAnother: another, action: { submit(save) })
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

  private func submit(_ use: @MainActor (Made) -> Void) {
    saving.clear()
    let made: Made
    do throws(TypedMeal.Problems) {
      made = try check()
      problems = nil
    } catch {
      problems = error
      announce([nameProblem, energyProblem].compactMap { $0 }.joined(separator: " "))
      return
    }
    use(made)
  }
}
