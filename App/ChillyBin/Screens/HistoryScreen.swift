import SwiftUI
import Tracking

/// The days before today, with the average of the last few. A day opens its meals.
struct HistoryScreen: View {
  let model: TodayModel
  let library: FoodLibrary
  @State private var reading = TodayModel.Reading<History>.loading
  @State private var count = Rules.historyDaysShownAtOnce
  @State private var opened: LocalDay?

  var body: some View {
    ReadingView(reading: reading, failure: "Your history couldn't be opened.", retry: read) {
      days($0)
    }
    .themed()
    .navigationTitle("History")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .navigationDestination(item: $opened) { day in
      DayScreen(model: model, library: library, day: day)
    }
    // Again once a meal is changed or deleted, or the unit is.
    .task(id: model.reads) { await read() }
  }

  private func read() async {
    reading = await model.history()
  }

  private func days(_ history: History) -> some View {
    Page(spacing: 10) {
      average(history.average)
      DayNotes(notes: [history.unreadableNote].compactMap(\.self))
      ForEach(history.months(first: count)) { month in
        CardNotes {
          Text(month.name).accessibilityAddTraits(.isHeader)
        }
        CardRows {
          ForEach(month.days) { row($0) }
        }
      }
      if history.hasMore(than: count) {
        CardRows {
          LinkRow(title: "Show more") { count += Rules.historyDaysShownAtOnce }
        }
      }
    }
  }

  private func average(_ average: History.Average) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      note(average.heading)
      if let figure = average.figureText {
        let number = Text(figure).font(.largeTitle.bold())
        Text("\(number) \(average.words)")
      } else {
        Text(average.words)
      }
      if let words = average.note { note(words) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .card()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(average.spoken)
    .accessibilityIdentifier("average")
  }

  private func note(_ words: String) -> some View {
    Text(words)
      .font(.subheadline)
      .foregroundStyle(Theme.Pair.muteOnCard.text.color)
  }

  private func row(_ day: History.Day) -> some View {
    FigureRow(name: day.title, note: day.note, figure: day.totalText, hasChevron: true) {
      opened = day.day
    }
    .accessibilityLabel(
      [day.title, day.note, day.spokenTotal].compactMap(\.self).joined(separator: ", ")
    )
    .accessibilityIdentifier("history-day")
  }
}
