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
  @State private var showsHistory = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    NavigationStack {
      today
        // Names the way back from a meal. Today has its own large title.
        .navigationTitle("Today")
        .toolbar(.hidden, for: .navigationBar)
        .changesMeal($editing, model: model, library: library)
        .navigationDestination(isPresented: $showsHistory) {
          HistoryScreen(model: model, library: library)
        }
    }
  }

  private var today: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).cornerGear()
      case .failed:
        OpenFailure(what: "Your meals couldn't be opened.") { await model.refresh() }
          .cornerGear()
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
      TitleRow(title: "Today", note: summary.day.text, openHistory: { showsHistory = true })
      // Where growth cannot be read, the notes say so below.
      // Sized by the width alone, so that nothing logged draws Sprig smaller. The page scrolls.
      SprigView(growth: summary.growth.drawn, trimsSky: true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 24)
      TotalCard(day: summary, saying: "Total today", setGoal: setGoal)
      DayNotes(notes: summary.notes)
      // Not "No meals yet" where there may be one that cannot be read.
      if !summary.meals.isEmpty || !summary.isMissingMeals {
        meals(summary)
      }
    }
    .footer("Log a meal") { goal.openLog() }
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
        ChangeableMealRow(meal: meal, unit: day.unit) { editing = meal }
      }
    }
  }
}
