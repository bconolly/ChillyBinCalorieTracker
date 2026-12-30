import SwiftUI
import Tracking

/// Searches the food table as the person types, and until then offers the latest meals again.
struct FindFoodScreen: View {
  private static let title = "Search foods"

  private struct Found {
    let text: String
    /// Nil when the table cannot be read.
    let foods: [Food]?
  }

  private struct Recent {
    /// Nil when they cannot be read.
    let meals: [Meal]?
  }

  let taker: FoodTaker
  let library: FoodLibrary
  /// Goes to typing a meal, with the name to start from.
  let typeIt: @MainActor (String) -> Void
  @State private var text = ""
  @State private var found: Found?
  @State private var shown = Rules.foodsShownAtOnce
  @State private var chosen: Food?
  @State private var recent: Recent?
  /// The food of a recent meal of one. Not the meal, which Today's stack opens to be changed.
  @State private var chosenAgain: MealFood?
  @State private var saving = Saving()
  @State private var refusal: String?
  @FocusState private var isSearching: Bool

  private var model: TodayModel { taker.model }

  private var isUnreadable: Bool { found.map { $0.foods == nil } ?? false }

  private var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

  /// What was searched for, when nothing matched it.
  private var unmatched: String? {
    guard !isBlank, let found, found.foods?.isEmpty == true else { return nil }
    // As it would be filled in, so that what is shown is plain and no longer than a name.
    let searched = Meal.name(from: found.text)
    return searched.isEmpty ? nil : searched
  }

  /// Whether typing it in is the main thing left to do.
  private var offersTyping: Bool { isUnreadable || unmatched != nil }

  var body: some View {
    Page {
      if isUnreadable {
        Text("The food list couldn't be opened. You can still type your meal in.")
          .keepsItsHeight()
        recentMeals
      } else {
        searchField
        results
      }
    }
    .scrollDismissesKeyboard(.immediately)
    .footer(
      "Type it in", isShown: offersTyping,
      action: { typeIt(Meal.name(from: text)) },
      above: {
        // Below the list it would be out of sight after many matches.
        if !offersTyping { cannotFind }
      }
    )
    .navigationTitle(Self.title)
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
    .onAppear { isSearching = true }
    .onChange(of: text) { shown = Rules.foodsShownAtOnce }
    .onChange(of: unmatched != nil) { _, isUnmatched in
      if isUnmatched { announce("No match") }
    }
    .task(id: text) {
      let foods = await library.matches(text)
      // A later search may already have answered.
      if !Task.isCancelled { found = Found(text: text, foods: foods) }
    }
  }

  private var searchField: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(Theme.Pair.muteOnField.text.color)
        .accessibilityHidden(true)
      TextField(
        "", text: $text,
        prompt: Text(Self.title).foregroundStyle(Theme.Pair.muteOnField.text.color)
      )
      .accessibilityLabel(Self.title)
      .focused($isSearching)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .submitLabel(.search)
      .frame(minHeight: 48)
      if !text.isEmpty {
        Button {
          text = ""
          isSearching = true
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(Theme.Pair.muteOnField.text.color)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Clear search")
      }
    }
    .foregroundStyle(Theme.Pair.field.text.color)
    .padding(.leading, 12)
    .background(Theme.Pair.field.background.color, in: .rect(cornerRadius: Theme.corner))
  }

  @ViewBuilder private var results: some View {
    if isBlank {
      recentMeals
    } else if let unmatched {
      noMatch(unmatched)
    } else if let foods = found?.foods {
      if !foods.isEmpty { list(foods) }
    } else {
      ProgressView().frame(maxWidth: .infinity)
    }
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

  private func list(_ foods: [Food]) -> some View {
    CardRows {
      ForEach(foods.prefix(shown)) { food in
        FoodRow(food: food, unit: model.unit) { chosen = food }
      }
      if foods.count > shown {
        LinkRow(title: "Show more") { shown += Rules.foodsShownAtOnce }
      }
    }
  }

  private func noMatch(_ searched: String) -> some View {
    VStack(spacing: 8) {
      Text("No match")
        .font(.title2.bold())
        .accessibilityAddTraits(.isHeader)
      Text("No food in the list matches “\(searched)”.")
      Text("The name will be filled in for you.")
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.mute.text.color)
    }
    .multilineTextAlignment(.center)
    .keepsItsHeight()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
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

/// One match: its name, its usual serve and that serve's energy.
private struct FoodRow: View {
  let food: Food
  let unit: EnergyUnit
  let action: @MainActor () -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let serve = food.usualServe
    let energy = (try? Portion(of: food, .serves(serve, count: 1)))?.energy
    let layout = typeSize.rowLayout
    Button(action: action) {
      layout {
        NameAndNote(name: food.name, note: serve.text)
        if let energy {
          Text(energy.text(in: unit))
        }
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
    }
    .buttonStyle(.plain)
    .accessibilityLabel(
      [food.name, serve.text, energy?.spoken(in: unit)].compactMap { $0 }.joined(separator: ", ")
    )
    .accessibilityIdentifier("food")
  }
}
