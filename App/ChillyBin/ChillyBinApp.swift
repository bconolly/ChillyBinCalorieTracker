import SwiftUI
import Tracking

@main
struct ChillyBinApp: App {
  @State private var model = TodayModel(
    log: TodayLog(clock: SystemClock()) { () throws(StoreError) in
      try SwiftDataStore(folder: ChillyBinApp.storeFolder)
    })

  var body: some Scene {
    WindowGroup {
      TodayScreen(model: model)
    }
  }

  private static var storeFolder: URL {
    #if DEBUG
      // For tests of the screens. It can only name a new folder among the temporary files.
      let asked = UserDefaults.standard.string(forKey: "temporaryStore")
      if let name = asked.flatMap(UUID.init(uuidString:)) {
        return URL.temporaryDirectory.appending(path: name.uuidString, directoryHint: .isDirectory)
      }
    #endif
    return SwiftDataStore.folder
  }
}
