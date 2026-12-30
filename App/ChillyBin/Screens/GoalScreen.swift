import SwiftUI
import Tracking

/// The Goal tab: "About you" until details are saved, then the goal screen until a goal is, then
/// the goal.
struct GoalScreen: View {
  /// A sheet over the tab, with what was saved when it was opened.
  private enum Editing: Identifiable {
    case details(GoalDetails)
    case goal(GoalDetails)

    var id: Bool {
      if case .goal = self { true } else { false }
    }
  }

  let model: GoalModel
  @State private var editing: Editing?
  @State private var isEnteringAgain = false

  var body: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      case .failed:
        OpenFailure(what: "Your details couldn't be opened.") { await model.refresh() }
      case .unreadableDetails(let hasGoal):
        if isEnteringAgain {
          AboutYouScreen(model: model, leadsToGoal: !hasGoal, onSaved: { isEnteringAgain = false })
        } else {
          OpenFailure(
            what: "Your saved details can't be read.",
            note: "You can enter them again. Saving replaces the old ones.",
            button: "Enter details again"
          ) { isEnteringAgain = true }
        }
      case .ready(.none):
        AboutYouScreen(model: model)
      case .ready(.some(let details)):
        saved(details)
      }
    }
    .themed()
    .task { await model.refresh() }
    .sheet(item: $editing) { sheet($0) }
  }

  @ViewBuilder private func saved(_ details: GoalDetails) -> some View {
    if let plan = details.plan {
      GoalSummary(
        model: model, profile: details.saved.profile, plan: plan,
        changeGoal: { editing = .goal(details) },
        changeDetails: { editing = .details(details) })
    } else {
      GoalSetupScreen(model: model, details: details, back: { editing = .details(details) })
        // Started again when the details change, as the suggestion comes from them.
        .id(details.saved.profile)
    }
  }

  private func sheet(_ editing: Editing) -> some View {
    CancellableSheet {
      switch editing {
      case .details(let details):
        AboutYouScreen(
          model: model, saved: details.saved.profile, leadsToGoal: details.plan == nil,
          onSaved: { self.editing = nil })
      case .goal(let details):
        GoalSetupScreen(model: model, details: details, onSaved: { self.editing = nil })
      }
    }
  }
}

private struct GoalSummary: View {
  let model: GoalModel
  let profile: Profile
  let plan: GoalPlan
  let changeGoal: @MainActor () -> Void
  let changeDetails: @MainActor () -> Void

  var body: some View {
    // Details corrected since the goal was saved can leave it below what the app will set.
    let isBelow = plan.isBelowBMIRange(at: profile.height)
    Page {
      ScreenTitle(title: "Goal")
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
      SettingsCard(model: model)
      CardRows {
        LinkRow(title: "Your details", action: changeDetails)
      }
    }
  }
}
