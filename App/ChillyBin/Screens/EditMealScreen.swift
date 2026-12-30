import SwiftUI
import Tracking

/// A saved meal, to change or delete.
struct EditMealScreen: View {
  let model: TodayModel
  /// Goes back once the meal is saved or deleted.
  let onDone: @MainActor () -> Void
  @State private var edit: EditMeal
  @State private var saving = Saving()
  @State private var isAsking = false
  /// Whether it was deleting that was last tried, for what to say if it fails.
  @State private var isDeleting = false

  init(model: TodayModel, meal: Meal, onDone: @escaping @MainActor () -> Void) {
    self.model = model
    self.onDone = onDone
    _edit = State(initialValue: EditMeal(meal, unit: model.unit))
  }

  var body: some View {
    MealForm(
      typed: $edit.typed, saveTitle: "Save changes", saving: saving,
      otherFailure: isDeleting
        ? "That didn't delete. The meal is still here, so try Delete meal again." : nil,
      check: { () throws(TypedMeal.Problems) in try edit.changed() },
      save: { changed in
        isDeleting = false
        try await model.change(edit.meal, to: changed)
        onDone()
      }
    ) {
      LinkRow(title: "Delete meal", minHeight: 52) { isAsking = true }
        .padding(.horizontal, 16)
        .card()
    }
    .navigationTitle(edit.meal.name)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .themed()
    .alert("Delete this meal?", isPresented: $isAsking) {
      Button("Delete", role: .destructive, action: delete)
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This can't be undone.")
    }
  }

  private func delete() {
    isDeleting = true
    saving.start {
      try await model.delete(edit.meal)
      onDone()
    }
  }
}
