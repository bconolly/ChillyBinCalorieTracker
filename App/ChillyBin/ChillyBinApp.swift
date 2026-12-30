import SwiftUI
import Tracking

@main
struct ChillyBinApp: App {
  @State private var today: TodayModel
  @State private var goal: GoalModel

  init() {
    // One log for both tabs, so that the store is opened once.
    let log = TodayLog(clock: SystemClock()) { () throws(StoreError) in
      try SwiftDataStore(folder: ChillyBinApp.storeFolder)
    }
    _today = State(initialValue: TodayModel(log: log))
    _goal = State(initialValue: GoalModel(log: log))
  }

  var body: some Scene {
    WindowGroup {
      TabView {
        Tab("Today", systemImage: "sun.max") {
          TodayScreen(model: today)
        }
        Tab("Goal", systemImage: "flag.fill") {
          GoalScreen(model: goal)
        }
      }
      .tint(Theme.Pair.link.text.color)
      .preferredColorScheme(.light)
    }
  }

  private static var storeFolder: URL {
    #if DEBUG
      // For tests of the screens. It can only name a new folder among the temporary files.
      if ProcessInfo.processInfo.arguments.contains("-temporaryStore") {
        let asked = UserDefaults.standard.string(forKey: "temporaryStore")
        // Going on would open the real store, which whoever asked for this did not want.
        guard let name = asked.flatMap(UUID.init(uuidString:)) else {
          fatalError("-temporaryStore needs a UUID after it")
        }
        return URL.temporaryDirectory.appending(path: name.uuidString, directoryHint: .isDirectory)
      }
    #endif
    return SwiftDataStore.folder
  }
}
