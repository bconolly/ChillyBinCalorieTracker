import SwiftUI
import Tracking

/// How to log a meal: a short panel of the ways, which then grows into the one chosen.
struct LogMealSheet: View {
  private enum Way: Equatable {
    case finding
    case typing(name: String)
  }

  let model: TodayModel
  let library: FoodLibrary
  /// Nil while the panel is shown.
  @State private var way: Way?
  /// What the panel's content takes, which grows with large text. A guess until it is measured.
  @State private var panelHeight: CGFloat = 230
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Group {
      if let way {
        CancellableSheet { screen(way) }
      } else {
        LogMealPanel(
          library: library, height: $panelHeight,
          search: { way = .finding }, typeIt: { way = .typing(name: "") })
      }
    }
    // Past what the screen can hold the system stops, and the panel scrolls.
    .presentationDetents(way == nil ? [.height(panelHeight)] : [.large])
    .presentationDragIndicator(way == nil ? .visible : .hidden)
    .presentationBackground(Theme.surface.color)
  }

  @ViewBuilder private func screen(_ way: Way) -> some View {
    switch way {
    case .finding:
      FindFoodScreen(
        model: model, library: library, typeIt: { self.way = .typing(name: $0) },
        onSaved: { dismiss() })
    case .typing(let name):
      TypeMealScreen(model: model, name: name, onSaved: { dismiss() })
    }
  }
}

/// One way a row. A new way goes above these.
private struct LogMealPanel: View {
  let library: FoodLibrary
  @Binding var height: CGFloat
  let search: @MainActor () -> Void
  let typeIt: @MainActor () -> Void
  @State private var foods: Int?

  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        Text("Log a meal")
          .font(.headline)
          .keepsItsHeight()
          .accessibilityAddTraits(.isHeader)
        CardRows {
          WayRow(
            image: "magnifyingglass", title: "Search foods",
            note: foods.map { "Pick from \($0.groupedText) foods" } ?? "Pick from the food list",
            action: search
          )
          .accessibilityIdentifier("searchFoods")
          WayRow(
            image: "pencil", title: "Type it in", note: "If you know the energy", action: typeIt
          )
          .accessibilityIdentifier("typeItIn")
        }
      }
      // Below the grabber.
      .padding(.top, 24)
      .padding([.horizontal, .bottom], 16)
      .onGeometryChange(for: CGFloat.self) { proxy in
        proxy.size.height
      } action: { measured in
        height = measured
      }
    }
    .scrollBounceBehavior(.basedOnSize)
    .themed()
    .task { foods = await library.count() }
  }
}

private struct WayRow: View {
  let image: String
  let title: String
  let note: String
  let action: @MainActor () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 14) {
        Image(systemName: image)
          .imageScale(.large)
          .foregroundStyle(Theme.Pair.linkOnCard.text.color)
          .frame(minWidth: 26)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 0) {
          Text(title)
          Text(note)
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.muteOnCard.text.color)
        }
        // A button centres lines that wrap unless told otherwise.
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow(minHeight: 64)
    }
    .buttonStyle(.plain)
  }
}
