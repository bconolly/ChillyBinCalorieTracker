import SwiftUI
import Tracking

/// The Goal tab: "About you" until details are saved.
struct GoalScreen: View {
  let model: GoalModel

  var body: some View {
    Group {
      switch model.state {
      case .loading:
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      case .failed:
        OpenFailure(what: "Your details couldn't be opened.") { await model.refresh() }
      case .ready(.none):
        AboutYouScreen(model: model)
      case .ready(.some(let saved)):
        SavedDetails(profile: saved.profile)
      }
    }
    .themed()
    .task { await model.refresh() }
  }
}

/// Where "Continue" leads. The goal itself is set from here.
private struct SavedDetails: View {
  let profile: Profile

  var body: some View {
    Form {
      Section {
        DetailRow(label: "Age", value: "\(profile.age.years)")
        DetailRow(label: "Height", value: profile.height.text)
        DetailRow(label: "Gender", value: profile.gender.words)
        DetailRow(label: "Weight now", value: profile.weight.text)
        DetailRow(label: "Activity", value: profile.activity.words)
      } header: {
        ScreenTitle(title: "Goal").textCase(nil)
      }
    }
    .scrollContentBackground(.hidden)
  }
}
