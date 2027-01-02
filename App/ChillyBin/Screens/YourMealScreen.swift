import SwiftUI
import Tracking

/// Where a screen's food goes: saved as a meal of its own, or listed in "Your meal".
@MainActor struct FoodTaker {
  let model: TodayModel
  /// The one meal of the sheet, so that its type is filled in once.
  let builder: Binding<MealBuilder>
  /// Set while a meal is being saved, to hold the sheet open.
  let isSaving: Binding<Bool>
  /// False for a food added from "Your meal".
  let isFirst: Bool
  var onSaved: @MainActor () -> Void
  var onListed: @MainActor () -> Void

  /// What the button that saves the meal says. It names the day of a missed meal, so that nothing
  /// is logged to the wrong one.
  var mealSaveTitle: String {
    builder.wrappedValue.missedOn.map { "Save for \($0.text)" } ?? "Save meal"
  }

  var saveTitle: String { isFirst ? mealSaveTitle : "Add to meal" }

  /// The two things done with a food: the button that keeps it, and "Add another food".
  enum Way {
    case saveMeal, addAnother
  }

  /// Puts the food where the button pressed says, and gives why it was refused.
  func put(_ food: MealFood, _ way: Way, with saving: Saving) -> String? {
    put([food], way, with: saving)
  }

  /// The same for several at once, such as the foods of a photo.
  func put(_ foods: [MealFood], _ way: Way, with saving: Saving) -> String? {
    refusalWords { () throws(Meal.FoodsRefusal) in
      switch way {
      case .saveMeal: try take(foods, with: saving)
      case .addAnother: try list(foods, with: saving)
      }
    }
  }

  /// `value` where "Add another food" is offered, which is not for a food added to a meal.
  func ifFirst<Value>(_ value: Value) -> Value? {
    isFirst ? value : nil
  }

  /// The same, and `done` is called once a food is saved or listed, before anything closes.
  func after(_ done: @escaping @MainActor () -> Void) -> FoodTaker {
    var taker = self
    taker.onSaved = { [onSaved] in
      done()
      onSaved()
    }
    taker.onListed = { [onListed] in
      done()
      onListed()
    }
    return taker
  }

  /// Saves a meal of these, or lists them when the meal is being put together.
  func take(_ foods: [MealFood], with saving: Saving) throws(Meal.FoodsRefusal) {
    guard isFirst else { return try list(foods, with: saving) }
    // On a copy, so that a save that fails leaves nothing listed to be added twice.
    var meal = builder.wrappedValue
    try meal.add(foods)
    try save(meal, with: saving)
  }

  func list(_ foods: [MealFood], with saving: Saving) throws(Meal.FoodsRefusal) {
    var meal = builder.wrappedValue
    try meal.add(foods)
    let listed = meal
    // Through `saving`, so that a second tap does not add them again.
    saving.start {
      builder.wrappedValue = listed
      onListed()
    }
  }

  /// Saves what is listed.
  func saveListed(with saving: Saving) throws(Meal.FoodsRefusal) {
    try save(builder.wrappedValue, with: saving)
  }

  private func save(_ builder: MealBuilder, with saving: Saving) throws(Meal.FoodsRefusal) {
    let meal = try builder.meal(clock: model.clock)
    // Checked first, as a save that does not start would never set the flag back.
    guard !saving.isRunning else { return }
    isSaving.wrappedValue = true
    saving.start {
      defer { isSaving.wrappedValue = false }
      try await model.save(meal, isMissed: builder.missedOn != nil)
      onSaved()
    }
  }
}

/// Reads out what has changed or gone wrong where nothing else would.
@MainActor func announce(_ words: String) {
  AccessibilityNotification.Announcement(words).post()
}

/// Why `act` was refused, which is also read out. Nil when it was done.
@MainActor func refusalWords(_ act: () throws(Meal.FoodsRefusal) -> Void) -> String? {
  do throws(Meal.FoodsRefusal) {
    try act()
    return nil
  } catch {
    announce(error.words)
    return error.words
  }
}

extension Meal.FoodsRefusal {
  var words: String {
    switch self {
    case .noFoods: "Add a food first."
    case .tooManyFoods: "A meal can have \(Rules.foodsInAMeal.upperBound) foods or fewer."
    case .tooMuchEnergy: "That is more energy than one meal can have."
    case .noTime: "Check the date and time on your iPhone."
    }
  }
}

extension Meal.Refusal {
  /// `unit` is the one the energy was typed in.
  func words(in unit: EnergyUnit) -> String {
    switch self {
    case .noName: "Enter a name."
    case .nameTooLong: "Use \(Meal.longestName) characters or fewer."
    case .nameNotPlain: "Use plain text in the name."
    case .tooMuchEnergy: TypedMeal.EnergyProblem.notAllowed.words(in: unit)
    case .noTime: Meal.FoodsRefusal.noTime.words
    }
  }
}

extension TypedMeal.EnergyProblem {
  func words(in unit: EnergyUnit) -> String {
    switch self {
    case .missing: "Enter the \(unit.name.lowercased())."
    case .notAllowed: Energy.mostPerMeal.rangeWords(in: unit)
    }
  }
}

extension Energy {
  /// What is said of a figure that is to be no more than this.
  func rangeWords(in unit: EnergyUnit) -> String {
    "Use a whole number from 0 to \(figureText(in: unit))."
  }
}

extension MealFood.Refusal {
  func words(in unit: EnergyUnit) -> String {
    switch self {
    case .name(let refusal): refusal.words(in: unit)
    case .amountTooLong: "Use a shorter amount."
    case .amountNotPlain: "Use plain text in the amount."
    case .tooMuchEnergy: Meal.FoodsRefusal.tooMuchEnergy.words
    }
  }
}

/// Which meal of the day it is, to be changed.
struct MealTypeRow: View {
  @Binding var type: MealType

  var body: some View {
    Menu {
      Picker("Meal", selection: $type) {
        ForEach(MealType.allCases, id: \.self) { Text($0.name).tag($0) }
      }
    } label: {
      DetailRow(label: "Meal", value: type.name, canPick: true)
    }
    .accessibilityLabel(DetailRow.spoken("Meal", type.name))
    .accessibilityIdentifier("meal-type")
  }
}

/// The foods of the meal being put together, the ways to add another, and the button that saves
/// them as one meal.
struct YourMealScreen<Adding: View>: View {
  let taker: FoodTaker
  /// The way of adding a food that is open.
  @Binding var adding: LogWay?
  @ViewBuilder let screen: (LogWay) -> Adding
  @State private var saving = Saving()
  @State private var refusal: String?

  var body: some View {
    MealPage(
      taker: taker, saveTitle: taker.mealSaveTitle, saving: saving, problem: problem,
      adding: $adding,
      screen: screen, onRemove: { refusal = nil }, save: save
    ) {}
    .heldWhile(saving.isRunning)
    .navigationTitle("Your meal")
  }

  private var problem: String? {
    refusal ?? saving.failureWords("Your foods are", again: taker.mealSaveTitle)
  }

  private func save() {
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in
      try taker.saveListed(with: saving)
    }
  }
}

/// A meal's foods, the ways to add another, its type and total, and the button that keeps it, for
/// a new meal and a saved one.
struct MealPage<Adding: View, Extra: View>: View {
  let taker: FoodTaker
  let saveTitle: String
  let saving: Saving
  /// Why what was last tried was refused or failed.
  let problem: String?
  /// The way of adding a food that is open.
  @Binding var adding: LogWay?
  @ViewBuilder let screen: (LogWay) -> Adding
  /// Given where a listed food can be changed.
  var change: (@MainActor (MealBuilder.Item) -> Void)?
  /// Told when a food is taken off, as what was said about the list no longer stands.
  let onRemove: @MainActor () -> Void
  let save: @MainActor () -> Void
  /// What follows the meal's type.
  @ViewBuilder let extra: Extra

  private var meal: MealBuilder { taker.builder.wrappedValue }

  var body: some View {
    Page {
      if !meal.items.isEmpty { foods }
      VStack(alignment: .leading, spacing: 6) {
        CardNotes { Text("Add another food").accessibilityAddTraits(.isHeader) }
        MealWays(
          camera: { adding = .scanning($0) }, search: { adding = .finding },
          typeIt: { adding = .typing(name: "") })
      }
      CardRows { MealTypeRow(type: taker.builder.type) }
      extra
      Spacer(minLength: 0)
      EnergyFigure(energy: meal.energy, unit: taker.model.unit, lead: "Total")
        .accessibilityIdentifier("meal-total")
        .frame(maxWidth: .infinity)
      Spacer(minLength: 0)
    }
    .footer(
      saveTitle, isEnabled: meal.canSave, action: save,
      above: { if let problem { PinnedNote(words: problem) } }
    )
    .disabled(saving.isRunning)
    .navigationDestination(item: $adding) { screen($0) }
  }

  private var foods: some View {
    CardRows {
      ForEach(meal.items) { item in
        ListedFoodRow(
          food: item.food, unit: taker.model.unit, open: opening(item), remove: { remove(item) })
      }
    }
  }

  private func opening(_ item: MealBuilder.Item) -> (@MainActor () -> Void)? {
    guard let change else { return nil }
    return { change(item) }
  }

  private func remove(_ item: MealBuilder.Item) {
    // A save that failed was of another list, and its words would stand in for what is wrong now.
    saving.clear()
    onRemove()
    taker.builder.wrappedValue.remove(item.id)
    announce("Removed \(item.food.name)")
  }
}

/// A food in the list: its name, amount and energy, and the button that takes it off.
private struct ListedFoodRow: View {
  let food: MealFood
  let unit: EnergyUnit
  /// Given where the food can be changed by tapping it.
  let open: (@MainActor () -> Void)?
  let remove: @MainActor () -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    HStack(spacing: 4) {
      tappable
        .accessibilityLabel(
          [food.name, food.amount, food.energy.spoken(in: unit)].filter { !$0.isEmpty }
            .joined(separator: ", ")
        )
        .accessibilityIdentifier("listed-food")
      Button(action: remove) {
        Image(systemName: "xmark")
          .foregroundStyle(Theme.Pair.muteOnCard.text.color)
          .frame(width: 44, height: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Remove \(food.name)")
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .cardRow(verticalPadding: 4)
  }

  @ViewBuilder private var tappable: some View {
    if let open {
      Button(action: open) {
        summary
          .frame(minHeight: 44)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Changes this food")
    } else {
      summary.accessibilityElement(children: .ignore)
    }
  }

  private var summary: some View {
    let layout = typeSize.rowLayout
    return layout {
      NameAndNote(name: food.name, note: food.amount)
      Text(food.energy.text(in: unit)).bold()
    }
  }
}
