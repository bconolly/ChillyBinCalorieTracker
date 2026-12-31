import SwiftUI
import Tracking

/// One food of a photo, to change how much of it there was or what it is, or to take it out of
/// the meal.
struct PhotoFoodScreen: View {
  let row: PhotoMeal.Row
  let library: FoodLibrary
  let unit: EnergyUnit
  let done: @MainActor (Portion) -> Void
  let choose: @MainActor (Food) -> Void
  let remove: @MainActor () -> Void
  @State private var isChoosing = false

  var body: some View {
    ZStack {
      if let portion = row.portion {
        ServeChange(portion: portion, unit: unit, done: done) {
          actions("Choose a different food")
        }
      } else {
        Page {
          NameHeading(name: row.name)
          Text("Not in the food list").foregroundStyle(Theme.Pair.problem.text.color)
          actions("Choose a food")
        }
      }
    }
    .themed()
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(isPresented: $isChoosing) {
      ChooseFoodScreen(seen: row.seenName, library: library, unit: unit, choose: choose)
    }
  }

  private func actions(_ chooseTitle: String) -> some View {
    CardRows {
      LinkRow(title: chooseTitle) { isChoosing = true }
      LinkRow(title: "Remove from meal", action: remove)
    }
  }
}

/// How much of a food that is in the list, which starts as the row has it. Nothing changes until
/// "Done".
private struct ServeChange<Actions: View>: View {
  let unit: EnergyUnit
  let done: @MainActor (Portion) -> Void
  let actions: Actions
  @State private var draft: PortionDraft
  @FocusState private var isWeighing: Bool

  init(
    portion: Portion, unit: EnergyUnit, done: @escaping @MainActor (Portion) -> Void,
    @ViewBuilder actions: () -> Actions
  ) {
    self.unit = unit
    self.done = done
    self.actions = actions()
    _draft = State(initialValue: PortionDraft(portion))
  }

  var body: some View {
    let portion = try? draft.portion()
    Page {
      NameHeading(name: draft.food.name)
      ServeChoices(draft: $draft)
      actions
      Spacer(minLength: 0)
      FoodCredit()
    }
    .footer(
      "Done", isEnabled: portion != nil,
      action: { if let portion { done(portion) } },
      above: { ServeFoot(draft: $draft, isWeighing: $isWeighing, unit: unit) })
  }
}
