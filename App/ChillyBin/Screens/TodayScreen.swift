import SwiftUI
import Tracking

struct TodayScreen: View {
  let model: TodayModel
  let library: FoodLibrary
  /// Goes to where daily energy is set.
  let setGoal: @MainActor () -> Void
  /// Holds whether "Log a meal" is up, as it holds back a celebration.
  let goal: GoalModel
  @State private var showsAll = false
  @State private var editing: Meal?
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    NavigationStack {
      today
        // Names the way back from a meal. Today has its own large title.
        .navigationTitle("Today")
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $editing) { meal in
          EditMealScreen(model: model, meal: meal) { editing.close(meal) }
        }
    }
  }

  private var today: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      case .failed:
        OpenFailure(what: "Your meals couldn't be opened.") { await model.refresh() }
      case .ready(let summary):
        day(summary)
      }
    }
    .themed()
    // The store is opened here, not at launch, as iOS may start the app while the phone is locked.
    .task { await model.refresh() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await model.refresh() } }
    }
    // Sent at midnight, and when the phone's clock or zone changes.
    .onReceive(
      NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)
    ) { _ in
      Task { await model.refresh() }
    }
    .sheet(
      isPresented: Bindable(goal).isLogging, onDismiss: { goal.logClosed() },
      content: { LogMealSheet(model: model, library: library) })
  }

  private func day(_ summary: DaySummary) -> some View {
    Page(spacing: 10) {
      VStack(alignment: .leading, spacing: 0) {
        ScreenTitle(title: "Today")
        Text(summary.day.text)
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.mute.text.color)
      }
      // Where growth cannot be read, the notes say so below.
      // Sized by the width alone, so that nothing logged draws Sprig smaller. The page scrolls.
      SprigView(growth: summary.growth.drawn, trimsSky: true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 24)
      total(summary)
      if !summary.notes.isEmpty {
        CardNotes {
          ForEach(summary.notes, id: \.self) { Text($0) }
        }
      }
      // Not "No meals yet" where there may be one that cannot be read.
      if !summary.meals.isEmpty || !summary.isMissingMeals {
        meals(summary)
      }
    }
    .footer("Log a meal") { goal.openLog() }
  }

  private func total(_ day: DaySummary) -> some View {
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
      .accessibilityLabel("Total today, \(day.spokenTotal)")
      .accessibilityIdentifier("total")
      if day.needsDailyEnergy {
        LinkRow(title: "Set your daily energy", minHeight: 44, action: setGoal)
      }
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .card()
  }

  private func meals(_ day: DaySummary) -> some View {
    let shown = day.shownMeals(all: showsAll)
    return CardRows {
      if day.meals.isEmpty {
        VStack(alignment: .leading, spacing: 0) {
          Text("No meals yet").foregroundStyle(Theme.Pair.bodyOnCard.text.color)
          Text("Log a meal to see its \(day.unit.name.lowercased()) here.")
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.muteOnCard.text.color)
        }
        .cardRow()
      }
      // Above the list, as what it brings back is older than what is shown.
      if day.hasMore && !showsAll {
        LinkRow(title: "Show more") { showsAll = true }
      }
      ForEach(shown) { meal in
        row(meal, in: day.unit)
      }
    }
  }

  private func row(_ meal: Meal, in unit: EnergyUnit) -> some View {
    Button {
      editing = meal
    } label: {
      HStack(spacing: 10) {
        // A button centres lines that wrap unless told otherwise.
        Text(meal.name)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text(meal.energy.text(in: unit))
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
    }
    .buttonStyle(.plain)
    .accessibilityHint("Change or delete this meal")
    .accessibilityLabel("\(meal.name), \(meal.energy.spoken(in: unit))")
    .accessibilityIdentifier("meal")
  }
}
