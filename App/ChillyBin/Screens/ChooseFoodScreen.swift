import SwiftUI
import Tracking

/// Picks the food in the list that a food seen in a photo is.
struct ChooseFoodScreen: View {
  let library: FoodLibrary
  let unit: EnergyUnit
  let choose: @MainActor (Food) -> Void
  @State private var query: FoodQuery

  /// `seen` is the name seen in the photo, which is what the person would type.
  init(
    seen: String, library: FoodLibrary, unit: EnergyUnit,
    choose: @escaping @MainActor (Food) -> Void
  ) {
    self.library = library
    self.unit = unit
    self.choose = choose
    _query = State(initialValue: FoodQuery(text: seen))
  }

  var body: some View {
    Page {
      if query.isUnreadable {
        Text("The food list couldn't be opened. Go back to keep or remove the food.")
          .keepsItsHeight()
      } else {
        FoodSearchField(text: $query.text)
        FoodMatches(
          query: $query, unit: unit,
          noMatchNote: "Try another word, or go back and remove the food.",
          choose: choose, blank: { EmptyView() })
      }
    }
    .searching($query, in: library)
    .navigationTitle("Choose a food")
    .themed()
  }
}
