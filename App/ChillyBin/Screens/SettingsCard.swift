import SwiftUI

/// One switch of Settings under its heading, with what is said of it beneath.
struct SettingsCard: View {
  let heading: String
  let title: String
  @Binding var isOn: Bool
  var isWaiting = false
  /// Shown in place of the switch, when which way it should be can't be read.
  var unread: String?
  var note: String?
  /// Why the switch did not move.
  let problem: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardNotes {
        Text(heading).accessibilityAddTraits(.isHeader)
      }
      CardRows {
        if let unread {
          Text(unread)
            .foregroundStyle(Theme.Pair.problem.text.color)
            .cardRow()
        } else {
          Toggle(title, isOn: $isOn)
            .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
            .cardRow()
            .disabled(isWaiting)
        }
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
