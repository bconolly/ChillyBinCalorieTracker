import SwiftUI

/// The rows of one part of Settings under its heading, with what is said of them beneath.
struct SettingsCard<Rows: View>: View {
  let heading: String
  var note: String?
  /// Why a change did not save.
  let problem: String?
  @ViewBuilder let rows: Rows

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardNotes {
        Text(heading).accessibilityAddTraits(.isHeader)
      }
      CardRows { rows }
      if note != nil || problem != nil {
        CardNotes {
          if let note { Text(note) }
          if let problem {
            Text(problem).foregroundStyle(Theme.Pair.body.text.color)
          }
        }
      }
    }
  }
}

/// A switch as a row of a card.
struct SettingsSwitch: View {
  let title: String
  @Binding var isOn: Bool

  var body: some View {
    Toggle(title, isOn: $isOn)
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
  }
}
