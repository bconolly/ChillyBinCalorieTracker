import SwiftUI
import Tracking

/// A way of getting a food.
enum LogWay: Hashable {
  /// The camera, opened on a meal or on a label.
  case scanning(CaptureSubject)
  case finding
  case typing(name: String)
}

/// How to log a meal: a short panel of the ways, which then grows into the one chosen.
struct LogMealSheet: View {
  let model: TodayModel
  let library: FoodLibrary
  /// Nil while the panel is shown.
  @State private var way: LogWay?
  /// What the panel's content takes, which grows with large text. A guess until it is measured.
  @State private var panelHeight: CGFloat = 370
  @State private var builder: MealBuilder
  /// Set once a food is listed, from when "Your meal" is what the sheet shows.
  @State private var isListed = false
  /// The way of adding another food that is open over "Your meal".
  @State private var adding: LogWay?
  /// While a meal is being saved, the sheet cannot be closed.
  @State private var isSaving = false
  @State private var isAsking = false
  /// Nil until read, or where it could not be.
  @State private var savedMeals: SavedMealList?
  /// Set while all the saved meals are listed.
  @State private var isListingSaved = false
  /// The adding of a saved meal in one tap.
  @State private var quickAdd = Saving()
  @Environment(AppLockKeeper.self) private var lock
  @Environment(\.dismiss) private var dismiss

  private static let addFailedWords = "That didn't log. Try + again."

  /// `missed` is the earlier day a meal is added to. Nil for a meal eaten now.
  init(model: TodayModel, library: FoodLibrary, missed: DaySummary? = nil) {
    self.model = model
    self.library = library
    _builder = State(
      initialValue: missed.map { MealBuilder(missedOn: $0.day, logged: $0.loggedTypes) }
        ?? MealBuilder(clock: model.clock, logged: model.loggedTypes))
  }

  var body: some View {
    Group {
      if isListed {
        yourMeal
      } else if isListingSaved {
        // "Done", as a rename or removal made there is already kept.
        BarSheet(button: "Done", placement: .confirmationAction, isEnabled: !isSaving) {
          allSavedMeals
        }
      } else if let way {
        CancellableSheet(canCancel: !isSaving) { screen(way, isFirst: true) }
      } else {
        LogMealPanel(
          missedOn: builder.missedOn, library: library, height: $panelHeight,
          camera: { way = .scanning($0) },
          search: { way = .finding }, typeIt: { way = .typing(name: "") }
        ) {
          if let problem = addProblem { PinnedNote(words: problem) }
          if let savedMeals {
            SavedMealsSection(list: savedMeals, unit: model.unit, add: add) {
              isListingSaved = true
            }
          }
        }
        .interactiveDismissDisabled(isSaving)
      }
    }
    .disabled(quickAdd.isRunning)
    // Again once one is renamed or removed.
    .task(id: model.reads) { savedMeals = await model.savedMeals() }
    .onChange(of: quickAdd.failed) { _, failed in
      if failed { announce(Self.addFailedWords, unlessCoveredBy: lock) }
    }
    // Past what the screen can hold the system stops, and the panel scrolls.
    .presentationDetents(isPanel ? [.height(panelHeight)] : [.large])
    .presentationDragIndicator(isPanel ? .visible : .hidden)
    .presentationBackground(Theme.surface.color)
  }

  private var isPanel: Bool { way == nil && !isListingSaved }

  private var addProblem: String? {
    quickAdd.failed ? Self.addFailedWords : nil
  }

  private var allSavedMeals: some View {
    SavedMealsScreen(
      model: model, list: savedMeals, missedOn: builder.missedOn, problem: addProblem, add: add)
  }

  /// Adds a saved meal, to the missed day where there is one, and closes the sheet.
  private func add(_ saved: SavedMeal) {
    quickAdd.start {
      isSaving = true
      defer { isSaving = false }
      try await model.add(saved, missedOn: builder.missedOn, as: UUID())
      dismiss()
    }
  }

  private var askBeforeClosing: (@MainActor () -> Void)? {
    guard builder.losesOnCancel else { return nil }
    return { isAsking = true }
  }

  private var yourMeal: some View {
    CancellableSheet(canCancel: !isSaving, ask: askBeforeClosing) {
      YourMealScreen(taker: taker(isFirst: false), adding: $adding) {
        screen($0, isFirst: false)
      }
    }
    .alert("Discard this meal?", isPresented: $isAsking) {
      Button("Discard", role: .destructive) { dismiss() }
      Button("Keep meal", role: .cancel) {}
    } message: {
      Text("The foods listed have not been saved.")
    }
  }

  private func taker(isFirst: Bool) -> FoodTaker {
    FoodTaker(
      model: model, builder: $builder, isSaving: $isSaving, isFirst: isFirst,
      onSaved: { dismiss() },
      onListed: {
        isListed = true
        adding = nil
      })
  }

  private func screen(_ way: LogWay, isFirst: Bool) -> some View {
    LogWayScreen(way: way, taker: taker(isFirst: isFirst), library: library) { name in
      if isFirst {
        self.way = .typing(name: name)
      } else {
        adding = .typing(name: name)
      }
    }
  }
}

/// The screen of one way of getting a food.
struct LogWayScreen: View {
  let way: LogWay
  let taker: FoodTaker
  let library: FoodLibrary
  /// Goes on to typing the food, with the name to start from.
  let typeIt: @MainActor (String) -> Void
  @Environment(\.photoSource) private var photoSource
  @Environment(\.labelReader) private var labelReader
  @Environment(\.labelAsker) private var labelAsker
  @Environment(\.foodRecogniser) private var foodRecogniser
  @Environment(\.foodChooser) private var foodChooser

  var body: some View {
    switch way {
    case .scanning(let subject):
      CaptureScreen(
        subject: subject, source: photoSource, reader: labelReader, asker: labelAsker,
        recogniser: foodRecogniser, chooser: foodChooser, library: library, taker: taker
      ) { typeIt("") }
    case .finding:
      FindFoodScreen(taker: taker, library: library, typeIt: typeIt)
    case .typing(let name):
      TypeMealScreen(taker: taker, name: name)
    }
  }
}

/// One way a row. A new way goes above these.
private struct LogMealPanel<Saved: View>: View {
  let missedOn: LocalDay?
  let library: FoodLibrary
  @Binding var height: CGFloat
  let camera: @MainActor (CaptureSubject) -> Void
  let search: @MainActor () -> Void
  let typeIt: @MainActor () -> Void
  /// What is offered above the ways.
  @ViewBuilder let saved: Saved
  @State private var foods: Int?

  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        VStack(spacing: 2) {
          Text(missedOn == nil ? "Log a meal" : "Add a missed meal")
            .font(.headline)
            .keepsItsHeight()
            .accessibilityAddTraits(.isHeader)
          if let missedOn {
            Text("For \(missedOn.weekdayAndDate)")
              .font(.subheadline)
              .keepsItsHeight()
          }
        }
        saved
        MealWays(
          notes: (
            "Of your meal", "From a packet",
            foods.map { "Pick from \($0.groupedText) foods" } ?? "Pick from the food list",
            "If you know the energy"
          ), camera: camera, search: search, typeIt: typeIt)
      }
      // Below the grabber.
      .padding(.top, 24)
      .padding([.horizontal, .bottom], 16)
      .onGeometryChange(for: CGFloat.self) { proxy in
        proxy.size.height
      } action: { measured in
        height = measured
      }
      .scrollsWithoutPressing()
    }
    .scrollBounceBehavior(.basedOnSize)
    .themed()
    .task { foods = await library.count() }
  }
}

/// The ways of getting a food, on the panel and in "Your meal".
struct MealWays: View {
  /// What each way is for, where the titles are not enough.
  var notes: (photo: String, scan: String, search: String, typeIt: String)?
  let camera: @MainActor (CaptureSubject) -> Void
  let search: @MainActor () -> Void
  let typeIt: @MainActor () -> Void

  var body: some View {
    CardRows {
      WayRow(image: "camera", title: "Take a photo", note: notes?.photo ?? "") { camera(.food) }
        .accessibilityIdentifier("takePhoto")
      WayRow(image: "doc.text", title: "Scan a label", note: notes?.scan ?? "") {
        camera(.label)
      }
      .accessibilityIdentifier("scanLabel")
      WayRow(
        image: "magnifyingglass", title: "Search foods", note: notes?.search ?? "",
        action: search
      )
      .accessibilityIdentifier("searchFoods")
      WayRow(image: "pencil", title: "Type it in", note: notes?.typeIt ?? "", action: typeIt)
        .accessibilityIdentifier("typeItIn")
    }
  }
}

private struct WayRow: View {
  let image: String
  let title: String
  let note: String
  let action: @MainActor () -> Void
  /// One width for every icon, the widest being the camera, so that the words line up.
  @ScaledMetric private var iconWidth: CGFloat = 34

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: image)
          .imageScale(.large)
          .foregroundStyle(Theme.Pair.linkOnCard.text.color)
          .frame(width: iconWidth)
          .accessibilityHidden(true)
        NameAndNote(name: title, note: note)
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow(minHeight: 64)
    }
    .buttonStyle(.plain)
  }
}
