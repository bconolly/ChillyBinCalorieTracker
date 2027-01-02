import Foundation
import SwiftData
import Tracking

/// The `TrackerStore` on the phone.
actor SwiftDataStore: TrackerStore {
  static let folder = URL.applicationSupportDirectory.appending(
    path: "Store", directoryHint: .isDirectory)
  static let fileName = "tracker.store"

  nonisolated let container: ModelContainer
  private let timeZone: TimeZone

  /// Never deletes or replaces what it cannot open.
  /// `files` is for tests to see what is asked of it, as the simulator keeps no file protection.
  /// `timeZone` is for working out the type of a meal saved before meals had one.
  init(
    folder: URL = SwiftDataStore.folder, files: FileManager = .default,
    timeZone: TimeZone = .current
  ) throws(StoreError) {
    self.timeZone = timeZone
    do {
      try files.createDirectory(at: folder, withIntermediateDirectories: true)
      let schema = Schema(versionedSchema: SchemaV5.self)
      // Left to itself, SwiftData syncs through iCloud once the app is allowed to use it.
      let configuration = ModelConfiguration(
        schema: schema, url: folder.appending(path: Self.fileName), cloudKitDatabase: .none)
      container = try ModelContainer(
        for: schema, migrationPlan: Plan.self, configurations: [configuration])
      Self.keepTypes(in: container, timeZone: timeZone)
      try Self.lockAway(folder, using: files)
    } catch {
      throw .cannotOpen
    }
  }

  func read() throws(StoreError) -> TrackerData {
    // The rows are only good while their context lasts.
    let context = ModelContext(container)
    // One meal that cannot be read must not hide the others. One left out of the fetch cannot
    // say its date. The count is taken after the rows, so it is never trusted to be the larger.
    let found = try Self.fetched(StoredMeal.self, in: context)
    var meals: [Meal] = []
    let leftOut = max(0, found.saved - found.rows.count)
    var unreadable: [LocalDay?] = Array(repeating: nil, count: leftOut)
    for row in found.rows {
      if let meal = row.meal(in: timeZone) {
        meals.append(meal)
      } else {
        unreadable.append(row.localDay)
      }
    }
    let profile: Result<SavedProfile?, StoreError>
    do {
      profile = .success(try Self.savedProfile(in: context)?.value)
    } catch {
      profile = .failure(error)
    }
    let goal: Result<Goal, StoreError>
    do {
      goal = .success(try Self.openGoal(in: context)?.value ?? .notSet)
    } catch {
      goal = .failure(error)
    }
    let unit: Result<EnergyUnit, StoreError>
    do {
      unit = .success(try Self.savedUnit(in: context)?.value ?? .calories)
    } catch {
      unit = .failure(error)
    }
    let growth: Result<Growth, StoreError>
    do {
      growth = .success(try Self.savedGrowth(in: context))
    } catch {
      growth = .failure(error)
    }
    let weighIns: Result<[WeighIn], StoreError>
    do {
      weighIns = .success(try Self.savedWeighIns(in: context))
    } catch {
      weighIns = .failure(error)
    }
    // As for meals: one that cannot be read is counted, and hides no other. Where none can be
    // fetched, only they are said to be unreadable, and the log is still shown.
    var savedMeals: Result<[SavedMeal], StoreError> = .failure(.unreadableData)
    var unreadableSaved = 0
    if let kept = try? Self.fetched(StoredSavedMeal.self, in: context) {
      let sound = kept.rows.compactMap(\.savedMeal)
      savedMeals = .success(sound)
      unreadableSaved = max(0, kept.saved - sound.count)
    }
    return TrackerData(
      meals: meals, profile: profile, goal: goal, unit: unit, growth: growth, weighIns: weighIns,
      unreadableMeals: unreadable, savedMeals: savedMeals,
      unreadableSavedMeals: unreadableSaved)
  }

  func requiresUnlock() throws(StoreError) -> Bool {
    let context = ModelContext(container)
    let saved = try Self.setting(StoredLock.self, in: context) { ["on": true, "off": false][$0] }
    return saved?.value ?? false
  }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {
    // A context of its own, dropped if anything fails, so that no part of a set is saved later.
    let context = ModelContext(container)
    context.autosaveEnabled = false
    // Only the last of a set is written, so that there is never more than one row.
    var profile: SavedProfile?
    var isReplacingProfile = false
    var unit: EnergyUnit?
    var requiresUnlock: Bool?
    var moves: [Goal.Change] = []
    // What the set has done to each meal so far, nil once deleted, as a fetch may not show what
    // is not yet saved.
    var meals: [UUID: StoredMeal?] = [:]
    do {
      for change in changes {
        switch change {
        case .addMeal(let meal):
          let isThere: Bool
          if let known = meals[meal.id] {
            isThere = known != nil
          } else {
            let same = FetchDescriptor<StoredMeal>(predicate: Self.meal(with: meal.id))
            isThere = try context.fetchCount(same) > 0
          }
          guard !isThere else { throw StoreError.alreadySaved }
          let row = StoredMeal(meal)
          context.insert(row)
          meals[meal.id] = row
        case .changeMeal(let meal):
          let new = StoredMeal(meal)
          Self.put(new, over: try row(of: meal.id, after: meals, in: context), in: context)
          meals[meal.id] = new
        case .deleteMeal(let id):
          context.delete(try row(of: id, after: meals, in: context))
          meals.updateValue(nil, forKey: id)
        case .saveProfile(let saved):
          profile = saved
        case .replaceProfile(let saved):
          profile = saved
          isReplacingProfile = true
        case .saveGoal(let move):
          moves.append(move)
        case .recordWeight(let weighIn):
          let next = try Self.record(weighIn, after: profile, moves, in: context)
          profile = next.profile
          if let move = next.move {
            moves.append(move)
          }
        case .saveUnit(let new):
          unit = new
        case .saveRequiresUnlock(let new):
          requiresUnlock = new
        // Settled together, once the rest of the set is in hand.
        case .logDay, .noteTarget, .closeDays, .keepSavedMeal, .changeSavedMeal, .removeSavedMeal,
          .useSavedMeal:
          break
        }
      }
      // Reading first refuses to write over what cannot be read. The old row is deleted and the
      // new one inserted in the one save, so a failed save keeps the old.
      if let profile {
        let new = StoredProfile(ProfileRecord(profile))
        if isReplacingProfile {
          try Self.replaceAll(with: new, in: context)
        } else {
          let old = try Self.savedProfile(in: context)?.row
          Self.put(new, over: old, in: context)
        }
      }
      try Self.write(moves, in: context)
      try Self.writeSavedMeals(changes, in: context)
      if let unit {
        try Self.replaceAll(with: StoredUnit(unit), in: context)
      }
      if let requiresUnlock {
        try Self.replaceAll(with: StoredLock(requiresUnlock), in: context)
      }
      try moveGrowth(changes, in: context)
      try context.save()
    } catch let refusal as StoreError {
      throw refusal
    } catch {
      throw .cannotSave
    }
  }

  /// Puts in the weigh-in, and gives the details and the goal's move that follow it from what
  /// the set has so far. The save that writes them writes the row too.
  private static func record(
    _ weighIn: WeighIn, after profile: SavedProfile?, _ moves: [Goal.Change],
    in context: ModelContext
  ) throws(StoreError) -> (profile: SavedProfile, move: Goal.Change?) {
    var details = profile
    if details == nil {
      details = try savedProfile(in: context)?.value
    }
    guard let details else { throw .notFound }
    var open = moves.last?.open
    if open == nil {
      open = try openGoal(in: context)?.value
    }
    context.insert(StoredWeighIn(WeighInRecord(weighIn)))
    return (details.weighed(weighIn), open?.after(.weighIn(weighIn.weight)))
  }

  /// Saves what the changes earn, in the same save as them. Growth or a day that cannot be read
  /// is left as it is, and the rest of the set is still saved. Any other failure fails the set.
  private func moveGrowth(_ changes: [TrackerChange], in context: ModelContext)
    throws(StoreError)
  {
    guard changes.contains(where: \.movesGrowth) else { return }
    let old: DayLedger
    do {
      old = try Self.ledger(in: context)
    } catch {
      guard error == .unreadableData else { throw error }
      return
    }
    // What is read is what was held before this set.
    let held = try read()
    let new = old.after(changes, on: held)
    if new.growth != old.growth {
      try Self.replaceAll(with: StoredGrowth(new.growth), in: context)
    }
    for (date, day) in new.days where day != old.days[date] {
      guard let record = DayRecord(day, on: date) else { continue }
      let key: Int? = DayRecord.key(of: date)
      let same = #Predicate<StoredDay> { $0.date == key }
      for row in try Self.every(StoredDay.self, where: same, in: context) {
        context.delete(row)
      }
      context.insert(StoredDay(record))
    }
  }

  private static func ledger(in context: ModelContext) throws(StoreError) -> DayLedger {
    let records = try every(StoredDay.self, in: context).map(\.record)
    return try DayLedger(growth: savedGrowth(in: context), records: records)
  }

  private static func savedGrowth(in context: ModelContext) throws(StoreError) -> Growth {
    let points = try every(StoredGrowth.self, in: context).map(\.points)
    guard let growth = Growth(saved: points) else { throw .unreadableData }
    return growth
  }

  private static func savedWeighIns(in context: ModelContext) throws(StoreError) -> [WeighIn] {
    var weighIns: [WeighIn] = []
    for row in try every(StoredWeighIn.self, in: context) {
      guard let record = row.record else { throw .unreadableData }
      weighIns.append(try record.checked())
    }
    return weighIns
  }

  /// The saved rows of one kind, or those of it that are `wanted`, and how many there are. A row
  /// with a required value missing is left out of a fetch without an error, so they are counted.
  private static func fetched<Row: PersistentModel>(
    _: Row.Type, where wanted: Predicate<Row>? = nil, in context: ModelContext
  ) throws(StoreError) -> (rows: [Row], saved: Int) {
    do {
      let all = FetchDescriptor<Row>(predicate: wanted)
      return (try context.fetch(all), try context.fetchCount(all))
    } catch { throw .cannotRead }
  }

  /// All of those rows, or unreadable when any is left out.
  private static func every<Row: PersistentModel>(
    _: Row.Type, where wanted: Predicate<Row>? = nil, in context: ModelContext
  ) throws(StoreError) -> [Row] {
    let found = try fetched(Row.self, where: wanted, in: context)
    guard found.rows.count == found.saved else { throw .unreadableData }
    return found.rows
  }

  /// The only current row of a kind and what it says, or nil when there is none. More than one,
  /// or one that fails its checks, is unreadable.
  private static func only<Row, Value>(
    _ rows: [Row], _ checked: (Row) throws(StoreError) -> Value
  ) throws(StoreError) -> (row: Row, value: Value)? {
    guard rows.count <= 1 else { throw .unreadableData }
    guard let row = rows.first else { return nil }
    return (row, try checked(row))
  }

  private static func meal(with id: UUID) -> Predicate<StoredMeal> {
    let wanted: UUID? = id
    return #Predicate { $0.mealID == wanted }
  }

  private static func savedMeal(with id: UUID) -> Predicate<StoredSavedMeal> {
    let wanted: UUID? = id
    return #Predicate { $0.savedID == wanted }
  }

  /// Makes the set's changes to saved meals, in turn. The save that writes the rest writes them.
  private static func writeSavedMeals(_ changes: [TrackerChange], in context: ModelContext)
    throws(StoreError)
  {
    var rows: SavedRows?
    for change in changes {
      switch change {
      case .keepSavedMeal, .changeSavedMeal, .removeSavedMeal, .useSavedMeal:
        var held: SavedRows
        if let rows {
          held = rows
        } else {
          held = try SavedRows(in: context)
        }
        try held.make(change)
        rows = held
      default:
        break
      }
    }
  }

  /// The row of a meal as the set has it so far. One that cannot be read is refused, so that it
  /// is left as it is.
  private func row(
    of id: UUID, after meals: [UUID: StoredMeal?], in context: ModelContext
  ) throws(StoreError) -> StoredMeal {
    let found: StoredMeal?
    if let known = meals[id] {
      found = known
    } else {
      let rows = try Self.every(StoredMeal.self, where: Self.meal(with: id), in: context)
      found = try Self.only(rows) { (row) throws(StoreError) -> Meal in
        guard let meal = row.meal(in: timeZone) else { throw .unreadableData }
        return meal
      }?.row
    }
    guard let found else { throw .notFound }
    return found
  }

  /// The one row of details and what it says, or nil when none is saved.
  private static func savedProfile(in context: ModelContext) throws(StoreError)
    -> (row: StoredProfile, value: SavedProfile)?
  {
    try only(every(StoredProfile.self, in: context)) { (row) throws(StoreError) -> SavedProfile in
      guard let record = row.record else { throw .unreadableData }
      return try record.checked()
    }
  }

  private static func savedUnit(in context: ModelContext) throws(StoreError)
    -> (row: StoredUnit, value: EnergyUnit)?
  {
    try setting(StoredUnit.self, in: context) { EnergyUnit(rawValue: $0) }
  }

  /// The one row of a setting and what it says, or nil when none is saved.
  private static func setting<Row: SettingRow, Value>(
    _: Row.Type, in context: ModelContext, _ read: (String) -> Value?
  ) throws(StoreError) -> (row: Row, value: Value)? {
    try only(every(Row.self, in: context)) { (row) throws(StoreError) in
      guard let value = row.name.flatMap(read) else { throw .unreadableData }
      return value
    }
  }

  /// Takes the place of every row of a kind, even ones that cannot be read, so it is only for
  /// what holds nothing to keep, or what the person has chosen to enter again. They are deleted one by one, which is certain to wait for the
  /// save.
  private static func replaceAll<Row: PersistentModel>(
    with new: Row, in context: ModelContext
  ) throws(StoreError) {
    for old in try every(Row.self, in: context) {
      context.delete(old)
    }
    context.insert(new)
  }

  private static func put<Row: PersistentModel>(
    _ new: Row, over old: Row?, in context: ModelContext
  ) {
    if let old {
      context.delete(old)
    }
    context.insert(new)
  }

  /// The row of the goal being worked on and what it says, or nil when there is none.
  private static func openGoal(in context: ModelContext) throws(StoreError)
    -> (row: StoredGoal, value: Goal)?
  {
    let rows = try every(StoredGoal.self, in: context)
    // A state that cannot be told apart could be the open goal, so it is not passed over.
    guard rows.allSatisfy({ GoalRecord.knows($0.state) }) else { throw .unreadableData }
    return try only(rows.filter { GoalRecord.isOpen($0.state) }) { (row) throws(StoreError) in
      guard let record = row.record else { throw .unreadableData }
      return try record.checked()
    }
  }

  /// Writes the moves in turn: the open goal's row is replaced, and each goal that starts or ends
  /// has a row. All in the one save, so a failed save keeps the old.
  private static func write(_ moves: [Goal.Change], in context: ModelContext) throws(StoreError) {
    guard !moves.isEmpty else { return }
    var open = try openGoal(in: context)?.row
    for move in moves {
      for goal in [move.goal, move.next].compactMap({ $0 }) {
        // Only no goal has no record, and no move leads there.
        guard let record = GoalRecord(goal) else { continue }
        if let old = open {
          context.delete(old)
        }
        let row = StoredGoal(record)
        context.insert(row)
        open = GoalRecord.isOpen(record.state) ? row : nil
      }
    }
  }

  /// Works out and keeps the type of each meal saved before meals had one, so that it does not
  /// change with the time zone. Opening never waits on it: a type that cannot be written is
  /// worked out at each read, and tried again at the next open.
  private static func keepTypes(in container: ModelContainer, timeZone: TimeZone) {
    let context = ModelContext(container)
    context.autosaveEnabled = false
    let without = FetchDescriptor<StoredMeal>(predicate: #Predicate { $0.mealType == nil })
    guard let rows = try? context.fetch(without) else { return }
    for row in rows {
      // A damaged row is left as it is.
      if let meal = row.meal(in: timeZone) {
        row.mealType = meal.type.rawValue
      }
    }
    try? context.save()
  }

  /// Makes the files unreadable while the phone is locked. SwiftData has no setting for it, and
  /// the files it makes are readable from the first unlock on.
  private static func lockAway(_ folder: URL, using files: FileManager) throws {
    for item in try files.folderAndItems(at: folder) {
      do {
        try files.setAttributes(
          [.protectionKey: FileProtectionType.complete],
          ofItemAtPath: item.path(percentEncoded: false))
      } catch CocoaError.fileNoSuchFile {
        // Gone since it was listed, so there is nothing to protect.
      }
    }
  }
}

extension SwiftDataStore {
  // A later version adds to this one through the plan, so that an older store opens with all of it.
  enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [StoredMeal.self] }

    @Model final class StoredMeal {
      // Not `.unique`: a broken constraint stops the app and logs the meal. `commit` checks instead.
      var mealID: UUID
      var name: String
      var kilojoules: Int
      var year: Int
      var month: Int
      var day: Int
      var loggedAt: Date

      init(_ meal: Meal) {
        mealID = meal.id
        name = meal.name
        kilojoules = meal.energy.kilojoules
        year = meal.day.year
        month = meal.day.month
        day = meal.day.day
        loggedAt = meal.loggedAt
      }
    }
  }

  /// Adds the person's details, goals, unit and lock switch. It may be changed only until a build holds real
  /// meals. After that it stays as it is, and new fields need a version 3.
  enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
      [
        SchemaV1.StoredMeal.self, StoredProfile.self, StoredGoal.self, StoredUnit.self,
        StoredLock.self,
      ]
    }

    /// The unit energy is shown in. Never more than one row.
    @Model final class StoredUnit {
      // Optional, as for the switch below.
      var name: String?

      init(_ unit: EnergyUnit) {
        name = unit.rawValue
      }
    }

    /// The "Require Face ID" switch, "on" or "off". Never more than one row.
    @Model final class StoredLock {
      // Optional, so that a row with nothing in it is still fetched: it reads as unreadable, and
      // can be deleted within a save.
      var name: String?

      init(_ isOn: Bool) {
        name = isOn ? "on" : "off"
      }
    }

    @Model final class StoredProfile {
      var age: Int
      var centimetres: Double
      var gender: String
      var kilograms: Double
      var activity: String
      /// The day the weight was given.
      var year: Int
      var month: Int
      var day: Int

      init(_ record: ProfileRecord) {
        age = record.age
        centimetres = record.centimetres
        gender = record.gender
        kilograms = record.kilograms
        activity = record.activity
        year = record.year
        month = record.month
        day = record.day
      }
    }

    /// A row for each goal. Ended ones are kept.
    @Model final class StoredGoal {
      var startKilograms: Double
      var goalKilograms: Double
      var targetKilojoules: Int
      // Optional, as SwiftData reads a missing number as 0, which is a count of its own. The other
      // numbers here and in the details are refused at 0.
      var quarters: Int?
      var state: String

      init(_ record: GoalRecord) {
        startKilograms = record.startKilograms
        goalKilograms = record.goalKilograms
        targetKilojoules = record.targetKilojoules
        quarters = record.quarters
        state = record.state
      }
    }
  }

  /// Adds Sprig's growth, what each date has earned and the weigh-ins, and lets meals and the
  /// details be missing values, so that such a row is still fetched and says what it can. It may be changed only until a build
  /// holds real meals, like the version before it. Every column it defines is optional, so that a
  /// row with one missing is still fetched.
  enum SchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
      [
        StoredMeal.self, StoredProfile.self, StoredGoal.self, StoredUnit.self, StoredLock.self,
        StoredDay.self, StoredGrowth.self, StoredWeighIn.self,
      ]
    }

    @Model final class StoredMeal {
      // Not `.unique`, as before. Missing numbers would otherwise be read as 0.
      var mealID: UUID?
      var name: String?
      var kilojoules: Int?
      var year: Int?
      var month: Int?
      var day: Int?
      var loggedAt: Date?

      init(_ meal: Meal) {
        mealID = meal.id
        name = meal.name
        kilojoules = meal.energy.kilojoules
        year = meal.day.year
        month = meal.day.month
        day = meal.day.day
        loggedAt = meal.loggedAt
      }
    }

    @Model final class StoredProfile {
      var age: Int?
      var centimetres: Double?
      var gender: String?
      var kilograms: Double?
      var activity: String?
      /// The day the weight was given.
      var year: Int?
      var month: Int?
      var day: Int?

      init(_ record: ProfileRecord) {
        age = record.age
        centimetres = record.centimetres
        gender = record.gender
        kilograms = record.kilograms
        activity = record.activity
        year = record.year
        month = record.month
        day = record.day
      }
    }

    /// What one date has earned. Never more than one row for a date.
    @Model final class StoredDay {
      var date: Int?
      var state: String?
      var targetKilojoules: Int?

      init(_ record: DayRecord) {
        date = record.date
        state = record.state
        targetKilojoules = record.targetKilojoules
      }
    }

    /// A row for each weigh-in. All are kept.
    @Model final class StoredWeighIn {
      var kilograms: Double?
      var year: Int?
      var month: Int?
      var day: Int?
      var loggedAt: Date?

      init(_ record: WeighInRecord) {
        kilograms = record.kilograms
        year = record.year
        month = record.month
        day = record.day
        loggedAt = record.at
      }
    }

    /// Sprig's growth points. Never more than one row.
    @Model final class StoredGrowth {
      var points: Int?

      init(_ growth: Growth) {
        points = growth.points
      }
    }
  }

  /// Adds each meal's type and foods. The name and total are still written, as earlier rows
  /// have nothing else.
  enum SchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }
    static var models: [any PersistentModel.Type] {
      [
        StoredMeal.self, SchemaV3.StoredProfile.self, SchemaV2.StoredGoal.self,
        SchemaV2.StoredUnit.self, SchemaV2.StoredLock.self, SchemaV3.StoredDay.self,
        SchemaV3.StoredGrowth.self, SchemaV3.StoredWeighIn.self,
      ]
    }

    @Model final class StoredMeal {
      // Not `.unique`, and all optional, as before.
      var mealID: UUID?
      var name: String?
      var kilojoules: Int?
      var year: Int?
      var month: Int?
      var day: Int?
      var loggedAt: Date?
      var mealType: String?
      /// The foods in their order, in one value: related rows have no order, and a meal could
      /// lose one.
      var foods: Data?

      init(_ meal: Meal) {
        let record = MealRecord(meal)
        mealID = meal.id
        name = record.name
        kilojoules = record.kilojoules
        year = meal.day.year
        month = meal.day.month
        day = meal.day.day
        loggedAt = meal.loggedAt
        mealType = record.type
        foods = record.foods
      }
    }
  }

  /// Adds the saved meals.
  enum SchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }
    static var models: [any PersistentModel.Type] {
      SchemaV4.models + [StoredSavedMeal.self]
    }

    @Model final class StoredSavedMeal {
      // Not `.unique`, and all optional, as for meals.
      var savedID: UUID?
      var name: String?
      /// As a meal's foods.
      var foods: Data?
      var lastUsed: Date?

      init(_ saved: SavedMeal) {
        let record = SavedMealRecord(saved)
        savedID = saved.id
        name = record.name
        foods = record.foods
        lastUsed = record.lastUsed
      }
    }
  }

  typealias StoredSavedMeal = SchemaV5.StoredSavedMeal
  typealias StoredDay = SchemaV3.StoredDay
  typealias StoredGrowth = SchemaV3.StoredGrowth
  typealias StoredWeighIn = SchemaV3.StoredWeighIn
  typealias StoredMeal = SchemaV4.StoredMeal
  typealias StoredProfile = SchemaV3.StoredProfile
  typealias StoredGoal = SchemaV2.StoredGoal
  typealias StoredUnit = SchemaV2.StoredUnit
  typealias StoredLock = SchemaV2.StoredLock

  enum Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
      [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self]
    }
    static var stages: [MigrationStage] {
      [
        .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
        .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
        .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
        .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
      ]
    }
  }
}

extension SwiftDataStore {
  /// The saved meals' rows as a set of changes has them so far, as a fetch may not show what is
  /// not yet saved. One that cannot be read is refused, so that it is left as it is.
  fileprivate struct SavedRows {
    private var rows: [StoredSavedMeal]
    /// Rows a fetch leaves out, which still count towards the most that can be kept.
    private let leftOut: Int
    private let context: ModelContext

    init(in context: ModelContext) throws(StoreError) {
      let found: (rows: [StoredSavedMeal], saved: Int)
      do {
        found = try SwiftDataStore.fetched(StoredSavedMeal.self, in: context)
      } catch {
        throw .unreadableData
      }
      rows = found.rows
      leftOut = max(0, found.saved - found.rows.count)
      self.context = context
    }

    mutating func make(_ change: TrackerChange) throws(StoreError) {
      switch change {
      case .keepSavedMeal(let new):
        let isThere = rows.contains { $0.savedID == new.id || $0.savedMeal?.foods == new.foods }
        guard !isThere else { throw .alreadySaved }
        guard rows.count + leftOut < Rules.mostSavedMeals else { throw .tooManySavedMeals }
        add(new)
      case .changeSavedMeal(let new):
        let index = try place(of: new.id)
        context.delete(rows.remove(at: index))
        add(new)
      case .removeSavedMeal(let id):
        let index = try place(of: id)
        context.delete(rows.remove(at: index))
      case .useSavedMeal(let id, let instant):
        let index = try place(of: id)
        rows[index].lastUsed = instant
      default:
        break
      }
    }

    private mutating func add(_ new: SavedMeal) {
      let row = StoredSavedMeal(new)
      context.insert(row)
      rows.append(row)
    }

    private func place(of id: UUID) throws(StoreError) -> Int {
      // One that a fetch leaves out is there all the same, and is refused as unreadable.
      if leftOut > 0 {
        let same = SwiftDataStore.savedMeal(with: id)
        _ = try SwiftDataStore.every(StoredSavedMeal.self, where: same, in: context)
      }
      let indices = rows.indices.filter { rows[$0].savedID == id }
      let found = try SwiftDataStore.only(indices) { (index) throws(StoreError) -> Int in
        guard rows[index].savedMeal != nil else { throw .unreadableData }
        return index
      }
      guard let found else { throw .notFound }
      return found.value
    }
  }
}

extension SwiftDataStore.StoredSavedMeal {
  /// Nil when the row is damaged.
  fileprivate var savedMeal: SavedMeal? {
    guard let savedID else { return nil }
    return SavedMealRecord(name: name, foods: foods, lastUsed: lastUsed).savedMeal(id: savedID)
  }
}

/// A setting kept as one word in a row of its own.
private protocol SettingRow: PersistentModel {
  var name: String? { get }
}

extension SwiftDataStore.StoredUnit: SettingRow {}
extension SwiftDataStore.StoredLock: SettingRow {}

extension SwiftDataStore.StoredDay {
  var record: DayRecord {
    DayRecord(date: date, state: state, targetKilojoules: targetKilojoules)
  }
}

extension SwiftDataStore.StoredWeighIn {
  /// Nil when a value is missing.
  var record: WeighInRecord? {
    guard let kilograms, let year, let month, let day, let loggedAt else { return nil }
    return WeighInRecord(kilograms: kilograms, year: year, month: month, day: day, at: loggedAt)
  }
}

extension SwiftDataStore.StoredProfile {
  /// Nil when a value is missing.
  var record: ProfileRecord? {
    guard let age, let centimetres, let gender, let kilograms, let activity, let year, let month,
      let day
    else { return nil }
    return ProfileRecord(
      age: age, centimetres: centimetres, gender: gender, kilograms: kilograms,
      activity: activity, year: year, month: month, day: day)
  }
}

extension SwiftDataStore.StoredGoal {
  /// Nil when the count of quarters passed is missing.
  var record: GoalRecord? {
    guard let quarters else { return nil }
    return GoalRecord(
      startKilograms: startKilograms, goalKilograms: goalKilograms,
      targetKilojoules: targetKilojoules, quarters: quarters, state: state)
  }
}

extension SwiftDataStore.StoredMeal {
  fileprivate var localDay: LocalDay? {
    guard let year, let month, let day else { return nil }
    return LocalDay(year: year, month: month, day: day)
  }

  /// Nil when the row is damaged.
  fileprivate func meal(in timeZone: TimeZone) -> Meal? {
    guard let mealID, let loggedAt, let localDay else { return nil }
    return MealRecord(name: name, kilojoules: kilojoules, type: mealType, foods: foods)
      .meal(id: mealID, day: localDay, loggedAt: loggedAt, timeZone: timeZone)
  }
}
