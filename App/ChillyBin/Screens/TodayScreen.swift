import SwiftUI
import Tracking

struct TodayScreen: View {
  let model: TodayModel
  @State private var isLogging = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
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
    .sheet(isPresented: $isLogging) {
      LogMealSheet(model: model)
    }
  }

  private func day(_ summary: DaySummary) -> some View {
    GeometryReader { screen in
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(title: "Today")
            Text(summary.day.text)
              .font(.subheadline)
              .foregroundStyle(Theme.Pair.mute.text.color)
          }
          SprigView()
            .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 24)
          total(summary.total)
          meals(summary.meals)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        // Fills the screen so that Sprig has the room left over, and scrolls when there is none.
        .frame(minHeight: screen.size.height)
      }
    }
    .footer("Log a meal") { isLogging = true }
  }

  private func total(_ total: Energy) -> some View {
    let number = Text(total.figureText(in: .calories)).font(.largeTitle.bold())
    return Text("\(number) Cal")
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .card()
      .accessibilityLabel("Total today, \(total.figureText(in: .calories)) Cal")
      .accessibilityIdentifier("total")
  }

  private func meals(_ meals: [Meal]) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if meals.isEmpty {
        Text("No meals yet").foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        Text("Log a meal to see its calories here.")
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.muteOnCard.text.color)
      }
      ForEach(meals) { meal in
        if meal.id != meals.first?.id { Divider().overlay(Theme.line.color) }
        row(meal)
      }
    }
    .padding(.leading, 16)
    .padding(.vertical, meals.isEmpty ? 10 : 0)
    .card()
  }

  private func row(_ meal: Meal) -> some View {
    HStack(spacing: 10) {
      Text(meal.name).frame(maxWidth: .infinity, alignment: .leading)
      Text("\(meal.energy.figureText(in: .calories)) Cal")
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .padding(.trailing, 16)
    .padding(.vertical, 4)
    .frame(minHeight: 52)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(meal.name), \(meal.energy.figureText(in: .calories)) Cal")
    .accessibilityIdentifier("meal")
  }
}
