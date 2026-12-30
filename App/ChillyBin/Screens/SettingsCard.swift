import SwiftUI

/// One switch of Settings under its heading, with what is said of it beneath.
struct SettingsCard: View {
  let heading: String
  let title: String
  @Binding var isOn: Bool
  var isWaiting = false
  var note: String?
  /// Why the switch did not move.
  let problem: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardNotes {
        Text(heading).accessibilityAddTraits(.isHeader)
      }
      CardRows {
        Toggle(title, isOn: $isOn)
          .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
          .cardRow()
          .disabled(isWaiting)
      }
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
