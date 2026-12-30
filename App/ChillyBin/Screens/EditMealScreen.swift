import SwiftUI
import Tracking

/// A saved meal opened, to change its type and foods or delete it. Nothing is stored until "Save
/// changes".
struct EditMealScreen: View {
  let model: TodayModel
  let library: FoodLibrary
  let meal: Meal
  /// Goes back once the meal is saved or deleted.
  let onDone: @MainActor () -> Void
  @State private var builder: MealBuilder
  @State private var saving = Saving()
  @State private var adding: LogWay?
  @State private var changing: MealBuilder.Item?
  @State private var refusal: String?
  @State private var isAsking = false
  /// Whether it was deleting that was last tried, for what to say if it fails.
  @State private var isDeleting = false

  init(
    model: TodayModel, library: FoodLibrary, meal: Meal, onDone: @escaping @MainActor () -> Void
  ) {
    self.model = model
    self.library = library
    self.meal = meal
    self.onDone = onDone
    _builder = State(initialValue: MealBuilder(changing: meal))
  }

  var body: some View {
    MealPage(
      taker: taker, saveTitle: "Save changes", saving: saving, problem: problem, adding: $adding,
      screen: { way in
        LogWayScreen(way: way, taker: taker, library: library) { adding = .typing(name: $0) }
          .toolbar(.hidden, for: .tabBar)
      },
      change: { changing = $0 }, onRemove: { refusal = nil }, save: save
    ) {
      CardRows {
        LinkRow(title: "Delete meal") { isAsking = true }
      }
    }
    .navigationDestination(item: $changing) { item in
      ChangeFoodScreen(food: item.food, unit: model.unit) { change(item, to: $0) }
    }
    .navigationTitle(builder.type.name)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .asksBeforeLeaving(builder.losesOnCancel, isSaving: saving.isRunning)
    .themed()
    .alert("Delete this meal?", isPresented: $isAsking) {
      Button("Delete", role: .destructive, action: delete)
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This can't be undone.")
    }
  }

  /// Foods added here are listed, never saved as a meal of their own.
  private var taker: FoodTaker {
    FoodTaker(
      model: model, builder: $builder, isSaving: .constant(false), isFirst: false,
      onSaved: {},
      onListed: {
        refusal = nil
        adding = nil
      })
  }

  private var problem: String? {
    if let refusal { return refusal }
    if saving.failed {
      return isDeleting
        ? "That didn't delete. The meal is still here, so try Delete meal again."
        : "That didn't save. What you typed is still here, so try Save changes again."
    }
    return builder.canSave ? nil : Meal.FoodsRefusal.noFoods.words
  }

  /// Gives why the food could not be put into the meal.
  private func change(_ item: MealBuilder.Item, to food: MealFood) -> String? {
    let words = refusalWords { () throws(Meal.FoodsRefusal) in
      try builder.change(item.id, to: food)
    }
    if words == nil {
      refusal = nil
      changing = nil
    }
    return words
  }

  private func save() {
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in
      let new = try builder.meal(clock: model.clock)
      guard !saving.isRunning else { return }
      isDeleting = false
      saving.start {
        try await model.change(meal, to: new)
        onDone()
      }
    }
  }

  private func delete() {
    guard !saving.isRunning else { return }
    refusal = nil
    isDeleting = true
    saving.start {
      try await model.delete(meal)
      onDone()
    }
  }
}

/// The name and energy of one food of a saved meal, which is stored when the meal is.
private struct ChangeFoodScreen: View {
  let old: MealFood
  /// Puts the food into the meal, and gives why it could not.
  let change: @MainActor (MealFood) -> String?
  private let filled: TypedMeal
  @State private var typed: TypedMeal
  @State private var saving = Saving()
  @State private var refusal: String?

  init(food: MealFood, unit: EnergyUnit, change: @escaping @MainActor (MealFood) -> String?) {
    old = food
    self.change = change
    filled = TypedMeal(filledWith: food, unit: unit)
    _typed = State(initialValue: filled)
  }

  var body: some View {
    MealForm(
      typed: $typed, saveTitle: "Done", saving: saving, heading: old.name, refusal: refusal,
      check: { () throws(TypedMeal.Problems) in try typed.food(over: old) },
      save: { refusal = change($0) }
    ) {}
    .navigationTitle("Change food")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .asksBeforeLeaving(typed.name != filled.name || typed.energy != filled.energy)
    .themed()
  }
}
