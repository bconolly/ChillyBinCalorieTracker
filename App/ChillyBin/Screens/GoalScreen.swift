import SwiftUI
import Tracking

/// The Goal tab: "About you" until details are saved, then the goal screen until a goal is, then
/// the goal.
struct GoalScreen: View {
  let model: GoalModel
  @State private var isEnteringAgain = false

  var body: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).cornerGear()
      case .failed:
        OpenFailure(
          what: "Your details couldn't be opened.", note: note("Nothing has been deleted.")
        ) { await model.refresh() }
        .cornerGear()
      case .unreadableDetails(let hasGoal):
        if isEnteringAgain {
          AboutYouScreen(model: model, leadsToGoal: !hasGoal, onSaved: { isEnteringAgain = false })
        } else {
          OpenFailure(
            what: "Your saved details can't be read.",
            note: note("You can enter them again. Saving replaces the old ones."),
            button: "Enter details again"
          ) { isEnteringAgain = true }
          .cornerGear()
        }
      case .ready(.none):
        AboutYouScreen(model: model)
      case .ready(.some(let details)):
        saved(details)
      }
    }
    .themed()
    .task { await model.refresh() }
    // A sheet would hide what the tab now has to say, such as that something can't be read.
    .onChange(of: model.state) {
      if case .ready(.some) = model.state { return }
      model.sheet = nil
    }
    .sheet(item: Bindable(model).sheet, onDismiss: { model.sheetClosed() }, content: { sheet($0) })
  }

  private func note(_ advice: String) -> String {
    [model.weighInNote, advice].compactMap(\.self).joined(separator: " ")
  }

  @ViewBuilder private func saved(_ details: GoalDetails) -> some View {
    if let plan = details.plan {
      GoalSummary(
        model: model, saved: details.saved, plan: plan,
        recordWeight: { model.open(.weight, details) },
        changeGoal: { model.open(.goal, details) },
        changeDetails: { model.open(.details, details) })
    } else {
      GoalSetupScreen(
        model: model, details: details, back: { model.open(.details, details) },
        recordWeight: { model.open(.weight, details) })
    }
  }

  @ViewBuilder private func sheet(_ opened: GoalModel.OpenSheet) -> some View {
    let details = opened.saved
    let close = { @MainActor in model.sheet.close(opened) }
    switch opened.kind {
    case .details:
      CancellableSheet {
        AboutYouScreen(
          model: model, saved: details.saved.profile, leadsToGoal: details.plan == nil,
          onSaved: close)
      }
    case .goal:
      CancellableSheet {
        GoalSetupScreen(model: model, details: details, onSaved: close)
      }
    case .weight:
      WeighInSheet(model: model, last: details.saved.profile.weight, onSaved: close)
    }
  }
}

private struct GoalSummary: View {
  let model: GoalModel
  let saved: SavedProfile
  let plan: GoalPlan
  let recordWeight: @MainActor () -> Void
  let changeGoal: @MainActor () -> Void
  let changeDetails: @MainActor () -> Void

  private var profile: Profile { saved.profile }

  var body: some View {
    // Details corrected since the goal was saved can leave it below what the app will set.
    let isBelow = plan.isBelowBMIRange(at: profile.height)
    Page {
      TitleRow(title: "Goal")
      WeightCard(saved: saved, record: recordWeight)
      CardRows {
        if isBelow {
          Text(
            "\(GoalPlan.Refusal.belowBMIRange.words(in: model.unit)) Then choose a new goal weight."
          )
          .foregroundStyle(Theme.Pair.problem.text.color)
          .cardRow()
        }
        DetailRow(label: "Goal weight", value: plan.goal.text)
        if !isBelow {
          DetailRow(
            label: plan.isMet(at: profile.weight) ? "Now" : "To go",
            value: plan.direction.toGo(from: profile.weight, to: plan.goal))
        }
        DetailRow(
          label: "Daily energy", value: plan.target.text(in: model.unit),
          spokenValue: plan.target.spoken(in: model.unit))
        LinkRow(
          title: isBelow ? "Choose a new goal weight" : "Change goal or energy",
          action: changeGoal)
      }
      CardRows {
        LinkRow(title: "Your details", action: changeDetails)
      }
    }
  }
}
