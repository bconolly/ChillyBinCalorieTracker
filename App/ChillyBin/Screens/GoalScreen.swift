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

  var body: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      case .failed:
        OpenFailure(what: "Your details couldn't be opened.") { await model.refresh() }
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
        profile: details.saved.profile, plan: plan,
        changeGoal: { editing = .goal(details) },
        changeDetails: { editing = .details(details) })
    } else {
      GoalSetupScreen(model: model, details: details, back: { editing = .details(details) })
        // Started again when the details change, as the suggestion comes from them.
        .id(details.saved.profile)
    }
  }

  private func sheet(_ editing: Editing) -> some View {
    NavigationStack {
      Group {
        switch editing {
        case .details(let details):
          AboutYouScreen(
            model: model, saved: details.saved.profile, leadsToGoal: details.plan == nil,
            onSaved: { self.editing = nil })
        case .goal(let details):
          GoalSetupScreen(model: model, details: details, onSaved: { self.editing = nil })
        }
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { self.editing = nil }
        }
      }
      .themed()
    }
  }
}

private struct GoalSummary: View {
  let profile: Profile
  let plan: GoalPlan
  let changeGoal: @MainActor () -> Void
  let changeDetails: @MainActor () -> Void

  var body: some View {
    // Details corrected since the goal was saved can leave it below what the app will set.
    let isBelow = plan.isBelowBMIRange(at: profile.height)
    Form {
      Section {
        if isBelow {
          Text("\(GoalPlan.Refusal.belowBMIRange.words) Then choose a new goal weight.")
            .foregroundStyle(Theme.Pair.problem.text.color)
        }
        DetailRow(label: "Goal weight", value: plan.goal.text)
        if !isBelow {
          DetailRow(label: "To go", value: plan.direction.toGo(from: profile.weight, to: plan.goal))
        }
        DetailRow(label: "Daily target", value: "\(plan.target.caloriesText) Cal")
        action(isBelow ? "Choose a new goal weight" : "Change goal or target", changeGoal)
      } header: {
        ScreenTitle(title: "Goal").textCase(nil)
      }
      Section {
        DetailRow(label: "Age", value: "\(profile.age.years)")
        DetailRow(label: "Height", value: profile.height.text)
        DetailRow(label: "Gender", value: profile.gender.words)
        DetailRow(label: "Weight now", value: profile.weight.text)
        DetailRow(label: "Activity", value: profile.activity.words)
        action("Change your details", changeDetails)
      }
    }
    .scrollContentBackground(.hidden)
  }

  private func action(_ title: String, _ run: @escaping @MainActor () -> Void) -> some View {
    Button(action: run) {
      Text(title)
        .foregroundStyle(Theme.Pair.linkOnCard.text.color)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }
  }
}
