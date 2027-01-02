import SwiftUI
import Tracking

/// One day before today: its total and its meals, each of which opens as on Today.
struct DayScreen: View {
  let model: TodayModel
  let library: FoodLibrary
  let day: LocalDay
  @State private var reading = TodayModel.Reading<DaySummary>.loading
  @State private var editing: Meal?
  @State private var adding: Missed?

  /// The day as it was when a missed meal was asked for, which the sheet keeps to.
  private struct Missed: Identifiable {
    let summary: DaySummary
    var id: LocalDay { summary.day }
  }

  var body: some View {
    ReadingView(reading: reading, failure: "Your meals couldn't be opened.", retry: read) {
      shown($0)
    }
    .themed()
    .navigationTitle(day.text)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .changesMeal($editing, model: model, library: library)
    .sheet(item: $adding) { missed in
      LogMealSheet(model: model, library: library, missed: missed.summary)
    }
    .task(id: model.reads) { await read() }
  }

  private func read() async {
    reading = await model.summary(on: day)
  }

  private func shown(_ summary: DaySummary) -> some View {
    Page(spacing: 10) {
      ScreenTitle(title: day.weekdayName)
      TotalCard(day: summary, saying: "Total")
      DayNotes(notes: summary.notesForAnotherDay)
      // Not "Nothing logged" where there may be a meal that cannot be read.
      if !summary.meals.isEmpty || !summary.isMissingMeals {
        meals(summary)
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      // A day dated ahead, as after travel, is not one a meal was missed on.
      if model.isBeforeToday(summary.day) {
        SecondButton(title: "Add a missed meal", isFilled: true) {
          adding = Missed(summary: summary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.surface.color)
      }
    }
  }

  private func meals(_ summary: DaySummary) -> some View {
    CardRows {
      if summary.meals.isEmpty {
        Text("Nothing logged")
          .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
          .cardRow()
      }
      ForEach(summary.meals) { meal in
        ChangeableMealRow(meal: meal, unit: summary.unit, hasChevron: true) { editing = meal }
      }
    }
  }
}

/// What stands for a screen until what it shows is read.
struct ReadingView<Value, Content: View>: View {
  let reading: TodayModel.Reading<Value>
  let failure: String
  let retry: @MainActor () async -> Void
  @ViewBuilder let content: (Value) -> Content

  var body: some View {
    switch reading {
    case .loading:
      ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
    case .failed:
      OpenFailure(what: failure, retry: retry)
    case .ready(let value):
      content(value)
    }
  }
}

/// A day's total against the target, as on Today.
struct TotalCard: View {
  let day: DaySummary
  /// What the total is read out as, before its figures.
  let saying: String
  /// Given where daily energy can be set from the card, when there is none.
  var setGoal: (@MainActor () -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      VStack(alignment: .leading, spacing: 8) {
        let number = Text(day.total.figureText(in: day.unit)).font(.largeTitle.bold())
        Text("\(day.totalLead)\(number) \(day.totalTail)")
          .frame(maxWidth: .infinity, alignment: .leading)
        // The figures beside it say the same, so nothing depends on seeing the bar.
        if let progress = day.progress {
          ProgressView(value: progress)
            .tint(Theme.accent.color)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(saying), \(day.spokenTotal)")
      .accessibilityIdentifier("total")
      if let setGoal, day.needsDailyEnergy {
        LinkRow(title: "Set your daily energy", minHeight: 44, action: setGoal)
      }
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .card()
  }
}

/// What of a day could not be read.
struct DayNotes: View {
  let notes: [String]

  var body: some View {
    if !notes.isEmpty {
      CardNotes {
        ForEach(notes, id: \.self) { Text($0) }
      }
    }
  }
}

/// A logged meal, which opens to be changed or deleted.
struct ChangeableMealRow: View {
  let meal: Meal
  let unit: EnergyUnit
  var hasChevron = false
  let open: @MainActor () -> Void

  var body: some View {
    MealRow(meal: meal, unit: unit, showsType: true, hasChevron: hasChevron, action: open)
      .accessibilityHint("Change or delete this meal")
      .accessibilityIdentifier("meal")
  }
}

extension View {
  /// Opens the meal being changed, and goes back once it is saved or deleted.
  func changesMeal(_ editing: Binding<Meal?>, model: TodayModel, library: FoodLibrary)
    -> some View
  {
    navigationDestination(item: editing) { meal in
      EditMealScreen(model: model, library: library, meal: meal) {
        editing.wrappedValue.close(meal)
      }
    }
  }
}
