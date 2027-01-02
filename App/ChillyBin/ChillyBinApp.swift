import SwiftData
import SwiftUI
import Tracking

@main
struct ChillyBinApp: App {
  private enum Screen { case today, goal }

  @State private var screen = Screen.today
  @State private var today: TodayModel
  @State private var goal: GoalModel
  /// Held here so that the food table is read once.
  @State private var library = FoodLibrary()
  @State private var keeper: AppLockKeeper
  @State private var cover: LockCover
  /// One for the app, so that its session is set up once.
  @State private var camera: any PhotoSource
  private let labelReader: any LabelTextReader
  private let labelAsker: any LabelAsker
  private let foodRecogniser: any FoodRecogniser
  private let foodChooser: any FoodChooser

  init() {
    // One log for both tabs, so that the store is opened once.
    let log = TodayLog(clock: SystemClock()) { () throws(StoreError) in
      let folder = ChillyBinApp.storeFolder
      let store = try SwiftDataStore(folder: folder)
      #if DEBUG
        ChillyBinApp.seed(store)
        return ChillyBinApp.reportingProtection(of: store, in: folder)
      #else
        return store
      #endif
    }
    _today = State(initialValue: TodayModel(log: log))
    _goal = State(initialValue: GoalModel(log: log))
    let keeper = AppLockKeeper(log: log, device: ChillyBinApp.deviceUnlock)
    _keeper = State(initialValue: keeper)
    _cover = State(initialValue: LockCover(keeper: keeper))
    _camera = State(initialValue: ChillyBinApp.photoSource)
    labelReader = ChillyBinApp.labelReader
    labelAsker = ChillyBinApp.labelAsker
    foodRecogniser = ChillyBinApp.foodRecogniser
    foodChooser = ChillyBinApp.foodChooser
  }

  var body: some Scene {
    WindowGroup {
      LockGate(keeper: keeper, cover: cover) {
        TabView(selection: $screen) {
          Tab("Today", systemImage: "sun.max", value: Screen.today) {
            TodayScreen(
              model: today, library: library, setGoal: { screen = .goal }, goal: goal)
          }
          Tab("Goal", systemImage: "flag.fill", value: Screen.goal) {
            GoalScreen(model: goal)
          }
        }
        // Before the environment below, so that the sheet has it too.
        .sheet(
          isPresented: $goal.isInSettings,
          onDismiss: {
            goal.settingsClosed()
            // Today is still on screen behind the sheet, so nothing else shows it the new unit.
            Task { await today.refresh() }
          },
          content: { SettingsScreen(model: goal) }
        )
        .environment(keeper)
        .environment(goal)
        .environment(\.photoSource, camera)
        .environment(\.labelReader, labelReader)
        .environment(\.labelAsker, labelAsker)
        .environment(\.foodRecogniser, foodRecogniser)
        .environment(\.foodChooser, foodChooser)
        // Inside the gate, so that the lock's own window covers this as it does every screen.
        .fullScreenCover(item: $goal.celebration) { celebration in
          CelebrationScreen(
            celebration: celebration, backToToday: { leaveCelebration(for: .today) },
            setNewGoal: { leaveCelebration(for: .goal) })
        }
      }
      .tint(Theme.Pair.link.text.color)
      .preferredColorScheme(.light)
    }
  }

  private func leaveCelebration(for next: Screen) {
    screen = next
    goal.celebration = nil
    // So that Today has the growth that was celebrated.
    Task { await today.refresh() }
  }

  private static var storeFolder: URL {
    #if DEBUG
      if let folder = testFolder { return folder }
    #endif
    return SwiftDataStore.folder
  }

  private static var deviceUnlock: any DeviceUnlock {
    #if DEBUG
      // For tests of the screens, and only beside a temporary store, so that it never opens what
      // anyone has saved.
      if let script = script("scriptedUnlock", among: ["pass", "failOnce"]) {
        return ScriptedDeviceUnlock(failsFirst: script == "failOnce")
      }
    #endif
    return FaceIDUnlock()
  }

  private static var photoSource: any PhotoSource {
    #if DEBUG
      // For tests of the screens, as a simulator has no camera.
      if let script = cameraScript { return ScriptedCamera(script) }
    #endif
    return CameraPhotoSource()
  }

  private static var labelReader: any LabelTextReader {
    #if DEBUG
      // Longer for tests of the screens, as a simulator just started is slow to read its first.
      if let script = cameraScript {
        if script.isPlate { return WordlessReader() }
        return VisionLabelReader(limit: .seconds(60))
      }
    #endif
    return VisionLabelReader()
  }

  private static var labelAsker: any LabelAsker {
    #if DEBUG
      // As for the foods.
      if let script = cameraScript { return ScriptedAsker(script: script) }
    #endif
    return OnDeviceLabelAsker()
  }

  private static var foodRecogniser: any FoodRecogniser {
    #if DEBUG
      // For tests of the screens, as a simulator cannot be relied on to have the model.
      if let script = cameraScript { return ScriptedRecogniser(script: script) }
    #endif
    return OnDeviceFoodRecogniser()
  }

  private static var foodChooser: any FoodChooser {
    #if DEBUG
      // As for the foods.
      if let script = cameraScript { return ScriptedChooser(script: script) }
    #endif
    return OnDeviceFoodChooser()
  }

  #if DEBUG
    private static var cameraScript: ScriptedCamera.Script? {
      script("scriptedCamera", among: ScriptedCamera.Script.allCases.map(\.rawValue))
        .flatMap(ScriptedCamera.Script.init(rawValue:))
    }

    /// Prints to Xcode's console what protects the store's files, now and after each save.
    private static func reportingProtection(
      of store: SwiftDataStore, in folder: URL
    ) -> any TrackerStore {
      #if targetEnvironment(simulator)
        print("Data protection: can't be checked in the simulator")
        return store
      #else
        let report: @Sendable () -> Void = { print(ProtectionCheck.report(of: folder)) }
        report()
        return CommitWatch(store: store, committed: report)
      #endif
    }

    /// What a test of the screens asks to find in its store, which only a temporary one is
    /// given: a meal of today with no energy, as damage would leave, or meals of earlier days.
    private static func seed(_ store: SwiftDataStore) {
      let arguments = ProcessInfo.processInfo.arguments
      let isDamaged = arguments.contains("-damagedMeal")
      let isPast = arguments.contains("-earlierDays")
      guard isDamaged || isPast else { return }
      guard testFolder != nil else { fatalError("seeded meals need -temporaryStore") }
      do {
        let context = ModelContext(store.container)
        if isDamaged {
          let meal = try Meal(
            name: "Damaged", energy: .zero, clock: SystemClock(), type: .snack)
          let row = SwiftDataStore.StoredMeal(meal)
          row.kilojoules = nil
          context.insert(row)
        }
        if isPast {
          for meal in try earlierMeals() {
            context.insert(SwiftDataStore.StoredMeal(meal))
          }
        }
        try context.save()
      } catch {
        fatalError("the seeded meals could not be saved")
      }
    }

    /// Two meals yesterday, one the day before, and one on each day of a month some weeks back,
    /// so that History has more than it lists at once.
    private static func earlierMeals() throws -> [Meal] {
      let clock = SystemClock()
      func meal(_ daysAgo: Int, _ type: MealType, _ name: String, _ calories: Int) throws -> Meal {
        try Meal(
          id: UUID(), name: name, energy: Energy(calories: calories) ?? .zero,
          day: clock.today.adding(days: -daysAgo),
          loggedAt: clock.now - Double(daysAgo) * 86_400, type: type)
      }
      let recent = try [
        meal(1, .breakfast, "Toast", 270), meal(1, .lunch, "Chicken sandwich", 560),
        meal(2, .breakfast, "Porridge", 620),
      ]
      let older = try (10...40).map { try meal($0, .dinner, "Soup", 300) }
      return recent + older
    }

    /// What a test of the screens asked to stand in for the phone. Only beside a temporary store,
    /// so that it never opens what anyone has saved.
    private static func script(_ name: String, among allowed: [String]) -> String? {
      guard ProcessInfo.processInfo.arguments.contains("-\(name)") else { return nil }
      let asked = UserDefaults.standard.string(forKey: name)
      guard testFolder != nil, let asked, allowed.contains(asked) else {
        fatalError("-\(name) needs one of \(allowed), and -temporaryStore")
      }
      return asked
    }

    /// The folder a test of the screens asked for. It can only name a new folder among the
    /// temporary files.
    private static var testFolder: URL? {
      guard ProcessInfo.processInfo.arguments.contains("-temporaryStore") else { return nil }
      let asked = UserDefaults.standard.string(forKey: "temporaryStore")
      // Going on would open the real store, which whoever asked for this did not want.
      guard let name = asked.flatMap(UUID.init(uuidString:)) else {
        fatalError("-temporaryStore needs a UUID after it")
      }
      return URL.temporaryDirectory.appending(path: name.uuidString, directoryHint: .isDirectory)
    }
  #endif
}

#if DEBUG
  /// Stands in for Face ID, which a test cannot pass on a simulator.
  private actor ScriptedDeviceUnlock: DeviceUnlock {
    private var fails: Bool

    init(failsFirst: Bool) {
      fails = failsFirst
    }

    func canCheck() -> Bool { true }

    func check() -> Bool {
      defer { fails = false }
      return !fails
    }
  }
#endif
