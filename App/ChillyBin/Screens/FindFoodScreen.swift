import SwiftUI
import Tracking

/// Searches the food table as the person types, and until then offers the latest meals again.
struct FindFoodScreen: View {
  private struct Recent {
    /// Nil when they cannot be read.
    let meals: [Meal]?
  }

  let taker: FoodTaker
  let library: FoodLibrary
  /// Goes to typing a meal, with the name to start from.
  let typeIt: @MainActor (String) -> Void
  @State private var query = FoodQuery()
  @State private var chosen: Food?
  @State private var recent: Recent?
  /// The food of a recent meal of one. Not the meal, which Today's stack opens to be changed.
  @State private var chosenAgain: MealFood?
  @State private var saving = Saving()
  @State private var refusal: String?

  private var model: TodayModel { taker.model }

  /// Whether typing it in is the main thing left to do.
  private var offersTyping: Bool { query.isUnreadable || query.unmatched != nil }

  var body: some View {
    Page {
      if query.isUnreadable {
        Text("The food list couldn't be opened. You can still type your meal in.")
          .keepsItsHeight()
        recentMeals
      } else {
        FoodSearchField(text: $query.text)
        FoodMatches(
          query: $query, unit: model.unit, noMatchNote: "The name will be filled in for you.",
          choose: { chosen = $0 }, blank: { recentMeals })
      }
    }
    .searching($query, in: library)
    .footer(
      "Type it in", isShown: offersTyping,
      action: { typeIt(Meal.name(from: query.text)) },
      above: {
        // Below the list it would be out of sight after many matches.
        if !offersTyping { cannotFind }
      }
    )
    .navigationTitle(FoodSearchField.title)
    .themed()
    .navigationDestination(item: $chosen) { food in
      // The tab bar stays away on every screen over an open meal, as a tap on the tab would
      // drop the changes to it with no question.
      FoodServeScreen(taker: taker, food: food)
        .toolbar(.hidden, for: .tabBar)
    }
    .navigationDestination(item: $chosenAgain) { food in
      LogAgainScreen(taker: taker, food: food)
        .toolbar(.hidden, for: .tabBar)
    }
    .task { recent = Recent(meals: await model.recentMeals()) }
  }

  /// Nothing is shown where no meal has been logged.
  @ViewBuilder private var recentMeals: some View {
    if let recent {
      if let meals = recent.meals {
        if !meals.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            CardNotes { Text("Recent").accessibilityAddTraits(.isHeader) }
            if let refusal {
              Text(refusal).font(.subheadline).keepsItsHeight()
            }
            CardRows {
              ForEach(meals) { meal in
                MealRow(meal: meal, unit: model.unit) { choose(meal) }
                  .accessibilityHint(
                    meal.foods.count == 1
                      ? "Fills in this meal to check" : "Adds its foods to your meal"
                  )
                  .accessibilityIdentifier("recent-meal")
              }
            }
          }
        }
      } else {
        Text("Your recent meals can't be read. Nothing has been deleted.")
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.mute.text.color)
          .keepsItsHeight()
      }
    }
  }

  /// A meal of one food is checked first. The foods of a larger one are all listed, to be changed
  /// there.
  private func choose(_ meal: Meal) {
    guard meal.foods.count > 1 else {
      chosenAgain = meal.foods.first
      return
    }
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in
      try taker.list(meal.foods, with: saving)
    }
  }

  private var cannotFind: some View {
    SideBySide(spacing: 4) { cannotFindParts }
      .font(.subheadline)
      .frame(maxWidth: .infinity)
  }

  @ViewBuilder private var cannotFindParts: some View {
    Text("Can't find it?")
      .foregroundStyle(Theme.Pair.mute.text.color)
    Button {
      typeIt("")
    } label: {
      Text("Type it in")
        .foregroundStyle(Theme.Pair.link.text.color)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
  }
}
