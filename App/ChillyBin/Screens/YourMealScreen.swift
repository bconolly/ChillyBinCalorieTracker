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
  let onSaved: @MainActor () -> Void
  let onListed: @MainActor () -> Void

  var saveTitle: String { isFirst ? "Save meal" : "Add to meal" }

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
    isSaving.wrappedValue = true
    saving.start {
      defer { isSaving.wrappedValue = false }
      try await model.save(meal)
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
    case .tooManyFoods: Meal.FoodsRefusal.tooManyFoods.words
    }
  }
}

extension TypedMeal.EnergyProblem {
  func words(in unit: EnergyUnit) -> String {
    switch self {
    case .missing: "Enter the \(unit.name.lowercased())."
    case .notAllowed: "Use a whole number from 0 to \(Energy.mostPerMeal.figureText(in: unit))."
    }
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

  private var meal: MealBuilder { taker.builder.wrappedValue }

  var body: some View {
    Page {
      if !meal.items.isEmpty { foods }
      VStack(alignment: .leading, spacing: 6) {
        CardNotes { Text("Add another food").accessibilityAddTraits(.isHeader) }
        MealWays(
          search: { adding = .finding }, typeIt: { adding = .typing(name: "") })
      }
      CardRows { MealTypeRow(type: taker.builder.type) }
      Spacer(minLength: 0)
      EnergyFigure(energy: meal.energy, unit: taker.model.unit, lead: "Total")
        .accessibilityIdentifier("meal-total")
        .frame(maxWidth: .infinity)
      Spacer(minLength: 0)
    }
    .footer("Save meal", isEnabled: meal.canSave, action: save, above: { problem })
    .disabled(saving.isRunning)
    .heldWhile(saving.isRunning)
    .navigationTitle("Your meal")
    .navigationDestination(item: $adding) { screen($0) }
  }

  private var foods: some View {
    CardRows {
      ForEach(meal.items) { item in
        ListedFoodRow(food: item.food, unit: taker.model.unit) { remove(item) }
      }
    }
  }

  @ViewBuilder private var problem: some View {
    let failed =
      saving.failed ? "That didn't save. Your foods are still here, so try Save meal again." : nil
    if let words = refusal ?? failed { PinnedNote(words: words) }
  }

  private func remove(_ item: MealBuilder.Item) {
    refusal = nil
    taker.builder.wrappedValue.remove(item.id)
    announce("Removed \(item.food.name)")
  }

  private func save() {
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in
      try taker.saveListed(with: saving)
    }
  }
}

/// A food in the list: its name, amount and energy, and the button that takes it off.
private struct ListedFoodRow: View {
  let food: MealFood
  let unit: EnergyUnit
  let remove: @MainActor () -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    HStack(spacing: 4) {
      layout {
        NameAndNote(name: food.name, note: food.amount)
        Text(food.energy.text(in: unit)).bold()
      }
      .accessibilityElement(children: .ignore)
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
}
