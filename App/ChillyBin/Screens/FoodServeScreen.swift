import SwiftUI
import Tracking

/// How much of a chosen food was eaten.
struct FoodServeScreen: View {
  let taker: FoodTaker
  @State private var draft: PortionDraft
  @State private var saving = Saving()
  @State private var refusal: String?
  @FocusState private var isWeighing: Bool

  private var model: TodayModel { taker.model }

  init(taker: FoodTaker, food: Food) {
    self.taker = taker
    _draft = State(initialValue: PortionDraft(food))
  }

  var body: some View {
    let portion = try? draft.portion()
    Page {
      NameHeading(name: draft.food.name)
      ServeChoices(draft: $draft)
      // Off the pinned card while the number pad is up, which leaves it little room.
      if taker.isFirst && isWeighing {
        CardRows { MealTypeRow(type: taker.builder.type) }
      }
      Spacer(minLength: 0)
      FoodCredit()
    }
    .footer(
      taker.saveTitle, isEnabled: portion != nil, addAnother: addAnother,
      action: { submit(.saveMeal) },
      above: {
        ServeFoot(
          draft: $draft, isWeighing: $isWeighing, unit: model.unit,
          failure: refusal
            ?? saving.failureWords("Your choices are", again: taker.saveTitle),
          mealType: taker.isFirst ? taker.builder.type : nil)
      }
    )
    .disabled(saving.isRunning)
    .heldWhile(saving.isRunning)
    .themed()
  }

  private var addAnother: (@MainActor () -> Void)? {
    let add: @MainActor () -> Void = { submit(.addAnother) }
    return taker.ifFirst(add)
  }

  private func submit(_ way: FoodTaker.Way) {
    // What is on screen now, so that the energy stored is the energy shown.
    guard let portion = try? draft.portion() else { return }
    saving.clear()
    let food: MealFood
    do throws(MealFood.Refusal) {
      food = try portion.mealFood()
    } catch {
      let words = error.words(in: model.unit)
      refusal = words
      announce(words)
      return
    }
    refusal = taker.put(food, way, with: saving)
  }
}
