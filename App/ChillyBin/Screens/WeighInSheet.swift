import SwiftUI
import Tracking

/// The weight now and the day it was given, with the way to record a new one.
struct WeightCard: View {
  let saved: SavedProfile
  let record: @MainActor () -> Void

  var body: some View {
    CardRows {
      DetailRow(
        label: "Weight now", value: saved.profile.weight.text,
        note: "Last recorded \(saved.weighedOn.text)"
      )
      .accessibilityIdentifier("weightNow")
      LinkRow(title: "Record weight", action: record)
        .accessibilityIdentifier("recordWeight")
    }
  }
}

/// A sheet to record the weight now, starting at the last one.
struct WeighInSheet: View {
  private let model: GoalModel
  private let last: Weight
  private let onSaved: @MainActor () -> Void
  @State private var form: WeighInForm

  init(model: GoalModel, last: Weight, onSaved: @escaping @MainActor () -> Void) {
    self.model = model
    self.last = last
    self.onSaved = onSaved
    _form = State(initialValue: WeighInForm(last: last))
  }

  var body: some View {
    // Not to be left part way through a save, when a second sheet could record it again.
    CancellableSheet(canCancel: !form.saving.isRunning) {
      Page {
        ScreenTitle(title: "Record weight")
        VStack(alignment: .leading, spacing: 6) {
          CardRows {
            WeightWheels(pick: $form.pick, restingAt: Int(last.kilograms))
          }
          if form.saving.failed {
            CardNotes {
              Text("That didn't save, so nothing was recorded. Try Save again.")
                .foregroundStyle(Theme.Pair.body.text.color)
            }
          }
        }
      }
      .footer("Save", isEnabled: form.pick.weight != nil && !form.saving.isRunning) {
        form.save(to: model, then: onSaved)
      }
      .disabled(form.saving.isRunning)
    }
  }
}
