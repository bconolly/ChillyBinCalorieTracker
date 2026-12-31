import SwiftUI
import Tracking

/// What is typed into a search of the food list, and what has matched it.
struct FoodQuery {
  struct Found {
    let text: String
    /// Nil when the table cannot be read.
    let foods: [Food]?
  }

  var text = ""
  var found: Found?
  /// How many of the matches are listed.
  var shown = Rules.foodsShownAtOnce

  var isUnreadable: Bool { found.map { $0.foods == nil } ?? false }

  var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

  /// What was searched for, when nothing matched it.
  var unmatched: String? {
    guard !isBlank, let found, found.foods?.isEmpty == true else { return nil }
    // As it would be filled in, so that what is shown is plain and no longer than a name.
    let searched = Meal.name(from: found.text)
    return searched.isEmpty ? nil : searched
  }
}

extension View {
  /// Keeps `query` matched against the food list as it is typed.
  func searching(_ query: Binding<FoodQuery>, in library: FoodLibrary) -> some View {
    let text = query.wrappedValue.text
    return scrollDismissesKeyboard(.immediately)
      .onChange(of: text) { query.wrappedValue.shown = Rules.foodsShownAtOnce }
      .onChange(of: query.wrappedValue.unmatched != nil) { _, isUnmatched in
        if isUnmatched { announce("No match") }
      }
      .task(id: text) {
        let foods = await library.matches(text)
        // A later search may already have answered.
        if !Task.isCancelled { query.wrappedValue.found = .init(text: text, foods: foods) }
      }
  }
}

/// The box a food is searched for in, which has the keyboard as it appears.
struct FoodSearchField: View {
  static let title = "Search foods"

  @Binding var text: String
  @FocusState private var isSearching: Bool

  var body: some View {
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
    .onAppear { isSearching = true }
  }
}

/// The foods that match what is typed, a page at a time, or that none does. `blank` is shown
/// while nothing is typed.
struct FoodMatches<Blank: View>: View {
  @Binding var query: FoodQuery
  let unit: EnergyUnit
  /// What to do when no food matches.
  let noMatchNote: String
  let choose: @MainActor (Food) -> Void
  @ViewBuilder let blank: () -> Blank

  var body: some View {
    if query.isBlank {
      blank()
    } else if let unmatched = query.unmatched {
      noMatch(unmatched)
    } else if let foods = query.found?.foods {
      if !foods.isEmpty { list(foods) }
    } else {
      ProgressView().frame(maxWidth: .infinity)
    }
  }

  private func list(_ foods: [Food]) -> some View {
    CardRows {
      ForEach(foods.prefix(query.shown)) { food in
        FoodRow(food: food, unit: unit) { choose(food) }
      }
      if foods.count > query.shown {
        LinkRow(title: "Show more") { query.shown += Rules.foodsShownAtOnce }
      }
    }
  }

  private func noMatch(_ searched: String) -> some View {
    VStack(spacing: 8) {
      Text("No match")
        .font(.title2.bold())
        .accessibilityAddTraits(.isHeader)
      // As it is, as the name may be one seen in a photo.
      Text(verbatim: "No food in the list matches “\(searched)”.")
      Text(noMatchNote)
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.mute.text.color)
    }
    .multilineTextAlignment(.center)
    .keepsItsHeight()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
