import Foundation
import SQLite3
import SwiftData
import Testing
import Tracking

@testable import ChillyBin

func newFolder() -> URL {
  URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

private func meal(_ name: String, kilojoules: Int = 1000, day: Int = 2) throws -> Meal {
  let day = try #require(LocalDay(year: 2027, month: 1, day: day))
  let energy = try #require(Energy(kilojoules: kilojoules))
  let now = Date()
  return try Meal(
    id: UUID(), name: name, energy: energy, day: day, loggedAt: now,
    type: .usual(at: now, in: .current))
}

private func path(_ url: URL) -> String {
  url.path(percentEncoded: false)
}

/// What protection was asked for, by file name. Kept apart from the file manager, which cannot
/// be used here once the store has it.
private final class Asked: @unchecked Sendable {
  var byName: [String: FileProtectionType] = [:]
}

private final class RecordingFiles: FileManager {
  private let asked: Asked
  /// A file of this name is gone by the time anything is asked of it.
  private let vanishing: String?

  init(_ asked: Asked, vanishing: String? = nil) {
    self.asked = asked
    self.vanishing = vanishing
    super.init()
  }

  override func setAttributes(
    _ attributes: [FileAttributeKey: Any], ofItemAtPath path: String
  ) throws {
    let name = URL(filePath: path).lastPathComponent
    if name == vanishing { try removeItem(atPath: path) }
    asked.byName[name] = attributes[.protectionKey] as? FileProtectionType
    try super.setAttributes(attributes, ofItemAtPath: path)
  }
}

/// Opens the file itself, for what SwiftData has no way to do.
private func withDatabase<T>(in folder: URL, _ work: (OpaquePointer?) throws -> T) throws -> T {
  var database: OpaquePointer?
  defer { sqlite3_close(database) }
  let file = folder.appending(path: SwiftDataStore.fileName)
  try #require(sqlite3_open(path(file), &database) == SQLITE_OK)
  return try work(database)
}

private func run(_ statement: String, in folder: URL) throws {
  try withDatabase(in: folder) { database in
    try #require(sqlite3_exec(database, statement, nil, nil, nil) == SQLITE_OK)
  }
}

private func saved() throws -> SavedProfile {
  let profile = try Profile(
    age: #require(Age(years: 40)), height: #require(Height(centimetres: 172)), gender: .female,
    weight: #require(Weight(kilograms: 82.4)), activity: .mostlyOnFoot)
  return try SavedProfile(
    profile: profile, weighedOn: #require(LocalDay(year: 2027, month: 1, day: 2)))
}

/// Made up.
private func savedGoal(target: Int = 1500) throws -> GoalPlan {
  try GoalPlan(
    profile: saved().profile, goal: #require(Weight(kilograms: 74)),
    target: #require(Energy(calories: target)))
}

private func firstGoal() throws -> TrackerChange {
  let plan = try savedGoal()
  return try .saveGoal(#require(Goal.notSet.after(.save(plan))))
}

/// The first goal replaced by one with another goal weight.
private func replacement() throws -> (old: Goal, new: GoalPlan, change: TrackerChange) {
  let old = try Goal.active(savedGoal(), quarters: 0)
  let new = try GoalPlan(
    profile: saved().profile, goal: #require(Weight(kilograms: 70)), target: savedGoal().target)
  return try (old, new, .saveGoal(#require(old.after(.save(new)))))
}

/// A store as an earlier version of the app made it.
private func makeStore(
  _ version: any VersionedSchema.Type, in folder: URL, holding fill: (ModelContext) throws -> Void
) throws {
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let schema = Schema(versionedSchema: version)
  let file = folder.appending(path: SwiftDataStore.fileName)
  let configuration = ModelConfiguration(schema: schema, url: file, cloudKitDatabase: .none)
  let container = try ModelContainer(for: schema, configurations: [configuration])
  let context = ModelContext(container)
  try fill(context)
  try context.save()
}

/// A store as the app made it before it kept the person's details.
private func makeVersionOneStore(in folder: URL, holding meals: [Meal]) throws {
  try makeStore(SwiftDataStore.SchemaV1.self, in: folder) { context in
    for meal in meals {
      context.insert(SwiftDataStore.SchemaV1.StoredMeal(meal))
    }
  }
}

/// A store as the app made it before it kept growth and days.
private func makeVersionTwoStore(in folder: URL, holding meals: [Meal]) throws {
  try makeStore(SwiftDataStore.SchemaV2.self, in: folder) { context in
    for meal in meals {
      context.insert(SwiftDataStore.SchemaV1.StoredMeal(meal))
    }
    try context.insert(SwiftDataStore.SchemaV2.StoredProfile(ProfileRecord(saved())))
    try context.insert(
      SwiftDataStore.StoredGoal(#require(GoalRecord(.active(savedGoal(), quarters: 1)))))
    context.insert(SwiftDataStore.StoredUnit(.kilojoules))
    context.insert(SwiftDataStore.StoredLock(true))
  }
}

private let sydney = TimeZone(identifier: "Australia/Sydney")!

/// Meals as the app kept them before they had foods and a type, at hours that are another meal's
/// in another zone. Each is given with the type it has in Sydney.
private func mealsFromBeforeFoods() throws -> [Meal] {
  let names = ["Toast", "Fish; chips and peas", "Cre\u{300}me", "寿司"]
  let types: [MealType] = [.breakfast, .lunch, .dinner, .snack]
  let hours = [8.0, 12, 18, 22]
  let day = try #require(LocalDay(year: 2027, month: 1, day: 2))
  // Midnight in Sydney.
  let midnight = Date(timeIntervalSince1970: 1_798_808_400)
  return try names.indices.map { index in
    try Meal(
      id: UUID(), name: names[index],
      energy: #require(Energy(kilojoules: 100 * index)), day: day,
      loggedAt: midnight + hours[index] * 3600, type: types[index])
  }
}

private func makeVersionThreeStore(in folder: URL, holding meals: [Meal]) throws {
  try makeStore(SwiftDataStore.SchemaV3.self, in: folder) { context in
    for meal in meals {
      context.insert(SwiftDataStore.SchemaV3.StoredMeal(meal))
    }
  }
}

/// A store as the app made it before it kept saved meals, with something of every kind.
private func makeVersionFourStore(
  in folder: URL, holding meals: [Meal], weighedIn weighIn: WeighIn
) throws {
  try makeStore(SwiftDataStore.SchemaV4.self, in: folder) { context in
    for meal in meals {
      context.insert(SwiftDataStore.SchemaV4.StoredMeal(meal))
    }
    try context.insert(SwiftDataStore.StoredProfile(ProfileRecord(saved())))
    try context.insert(
      SwiftDataStore.StoredGoal(#require(GoalRecord(.active(savedGoal(), quarters: 1)))))
    context.insert(SwiftDataStore.StoredUnit(.kilojoules))
    context.insert(SwiftDataStore.StoredLock(true))
    let day = DayRecord(date: 2027_01_02, state: "logged", targetKilojoules: nil)
    context.insert(SwiftDataStore.StoredDay(day))
    context.insert(SwiftDataStore.StoredGrowth(Growth().after(.milestone)))
    context.insert(SwiftDataStore.StoredWeighIn(WeighInRecord(weighIn)))
  }
}

private let withoutType = "ZSTOREDMEAL WHERE ZMEALTYPE IS NULL"

private func rowsOnDisk(in folder: URL, table: String = "ZSTOREDMEAL") throws -> Int {
  try withDatabase(in: folder) { database in
    var query: OpaquePointer?
    defer { sqlite3_finalize(query) }
    let count = "SELECT COUNT(*) FROM \(table)"
    try #require(sqlite3_prepare_v2(database, count, -1, &query, nil) == SQLITE_OK)
    try #require(sqlite3_step(query) == SQLITE_ROW)
    return Int(sqlite3_column_int(query, 0))
  }
}

/// Writes over one column of every row. `damage` is for example "age = 17".
private func damageRows(of table: String, _ damage: String, in folder: URL) throws {
  let column = "Z" + damage.prefix { $0 != " " }.uppercased()
  try run("UPDATE \(table) SET \(column) \(damage.drop { $0 != "=" })", in: folder)
}

/// A save that fails part way through. It is an arithmetic error, as Core Data stops the app on a
/// broken constraint, which this store has none of.
private func refuseToInsert(into table: String, when condition: String, in folder: URL) throws {
  let trigger = """
    CREATE TRIGGER refuse BEFORE INSERT ON \(table) WHEN \(condition)
    BEGIN SELECT abs(-9223372036854775808); END
    """
  try run(trigger, in: folder)
}

@Suite struct SwiftDataStoreTests {
  @Test func keepsTheContractAndReadsItAllBackAfterReopening() async throws {
    let folder = newFolder()
    let saved = try await checkTrackerStoreContract(SwiftDataStore(folder: folder))
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == saved)
    // Equal strings can be spelt differently, and names must come back as they were.
    #expect(
      reopened.meals.map { Array($0.name.unicodeScalars) }
        == saved.meals.map { Array($0.name.unicodeScalars) })
  }

  @Test func anOlderStoreOpensWithEveryMealAndCanThenSaveDetails() async throws {
    let folder = newFolder()
    let meals = try [meal("Toast"), meal("Soup"), meal("Crème brûlée")]
    try makeVersionOneStore(in: folder, holding: meals)
    let store = try SwiftDataStore(folder: folder)
    #expect(try await store.read() == TrackerData(meals: meals))
    let details = try saved()
    try await store.commit([.saveProfile(details)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(meals: meals, profile: .success(details)))
  }

  @Test(arguments: [
    "age = 17", "age = NULL", "kilograms = NULL", "centimetres = 0", "gender = 'other'",
    "kilograms = -1", "activity = NULL",
    "month = 13", "centimetres = NULL", "year = NULL", "month = NULL", "day = NULL",
  ])
  func badDetailsAreReportedAndKeptAndTheMealsStillRead(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .saveProfile(saved())])
    try damageRows(of: "ZSTOREDPROFILE", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let data = try await store.read()
    #expect(data == TrackerData(meals: [toast], profile: .failure(.unreadableData)))
    // Nothing may be written over what cannot be read.
    let changes = try [TrackerChange.saveProfile(saved())]
    await #expect(throws: StoreError.unreadableData) { try await store.commit(changes) }
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDPROFILE") == 1)
    #expect(try await store.read() == data)
  }

  @Test(arguments: [0, 1, 40])
  func aStoreFromBeforeGrowthOpensWithEverythingInIt(count: Int) async throws {
    let folder = newFolder()
    let meals = try (0..<count).map { try meal("Meal \($0)") }
    try makeVersionTwoStore(in: folder, holding: meals)
    let store = try SwiftDataStore(folder: folder)
    let expected = try TrackerData(
      meals: meals, profile: .success(saved()),
      goal: .success(.active(savedGoal(), quarters: 1)), unit: .success(.kilojoules))
    #expect(try await store.read() == expected)
    #expect(try await store.requiresUnlock())
    // Nothing for what was saved before, and the next day earns as usual.
    try await store.commit([.closeDays(before: #require(LocalDay(year: 9999, month: 1, day: 1)))])
    #expect(try await store.read() == expected)
    let next = try meal("Jam", day: 3)
    try await store.save(next)
    #expect(try await store.read().growth.get().points == 2)
  }

  @Test func growthAndDaysAreKeptAndEarnedOnce() async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let store = try SwiftDataStore(folder: folder)
    // 1,000 kJ against a target of 6,276 kJ, and then a day near it.
    try await store.commit([firstGoal()])
    try await store.save(toast)
    let near = try meal("Stew", kilojoules: 6000, day: 3)
    try await store.save(near)
    let reopened = try SwiftDataStore(folder: folder)
    try await reopened.commit([.closeDays(before: #require(LocalDay(year: 2027, month: 1, day: 4)))]
    )
    #expect(try await reopened.read().growth.get().points == 5)
    try await reopened.delete(toast)
    try await reopened.save(meal("Soup"))
    try await reopened.commit([.closeDays(before: #require(LocalDay(year: 2028, month: 1, day: 1)))]
    )
    let again = try await SwiftDataStore(folder: folder).read()
    #expect(try again.growth.get().points == 5)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDDAY") == 2)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGROWTH") == 1)
  }

  @Test(arguments: ["ZSTOREDDAY", "ZSTOREDGROWTH"])
  func aMealWhoseGrowthFailsToSaveIsNotSaved(table: String) async throws {
    let folder = newFolder()
    _ = try SwiftDataStore(folder: folder)
    try refuseToInsert(into: table, when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let toast = try meal("Toast")
    await #expect(throws: StoreError.cannotSave) { try await store.save(toast) }
    #expect(try await SwiftDataStore(folder: folder).read() == TrackerData())
  }

  @Test(arguments: ["points = NULL", "points = -1", "points = 'x'", "points = 2000000"])
  func growthThatCannotBeReadIsKeptAndStopsNoMeal(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).save(toast)
    try damageRows(of: "ZSTOREDGROWTH", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let soup = try meal("Soup", day: 3)
    try await store.save(soup)
    let data = try await store.read()
    #expect(data == TrackerData(meals: [toast, soup], growth: .failure(.unreadableData)))
    // Neither written over nor added to, and no day is used up.
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGROWTH") == 1)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDDAY") == 1)
  }

  @Test(arguments: [
    "state = 'other'", "state = NULL", "targetkilojoules = -1", "targetkilojoules = 'x'",
    "targetkilojoules = 9223372036854775807",
  ])
  func aDayThatCannotBeReadEarnsNothingMoreAndIsKept(damage: String) async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).save(meal("Toast"))
    try damageRows(of: "ZSTOREDDAY", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    try await store.save(meal("Soup"))
    try await store.commit([.closeDays(before: #require(LocalDay(year: 2028, month: 1, day: 1)))])
    let data = try await store.read()
    #expect(data.meals.count == 2)
    #expect(try data.growth.get().points == 2)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDDAY") == 1)
  }

  /// The first goal is from 82.4 kg to 74 kg, so this is past one quarter.
  private func weighIn(_ kilograms: Double = 80) throws -> WeighIn {
    let day = try #require(LocalDay(year: 2027, month: 1, day: 5))
    let weight = try #require(Weight(kilograms: kilograms))
    return WeighIn(weight: weight, at: Date(timeIntervalSince1970: 1_800_000_000.5), day: day)
  }

  private func storeWithAGoal(in folder: URL) async throws {
    try await SwiftDataStore(folder: folder).commit([.saveProfile(saved()), firstGoal()])
  }

  @Test func aWeighInIsKeptWithTheWeightTheGoalAndItsGrowth() async throws {
    let folder = newFolder()
    try await storeWithAGoal(in: folder)
    let first = try weighIn()
    try await SwiftDataStore(folder: folder).commit([.recordWeight(first)])
    let data = try await SwiftDataStore(folder: folder).read()
    #expect(data.weighIns == .success([first]))
    #expect(try data.profile.get() == saved().weighed(first))
    #expect(try data.goal.get() == .active(savedGoal(), quarters: 1))
    #expect(data.growth == .success(Growth().after(.milestone)))
  }

  @Test(arguments: ["ZSTOREDWEIGHIN", "ZSTOREDPROFILE", "ZSTOREDGOAL", "ZSTOREDGROWTH"])
  func aWeighInThatFailsToSaveChangesNothing(table: String) async throws {
    let folder = newFolder()
    try await storeWithAGoal(in: folder)
    let before = try await SwiftDataStore(folder: folder).read()
    try refuseToInsert(into: table, when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let change = try TrackerChange.recordWeight(weighIn())
    await #expect(throws: StoreError.cannotSave) { try await store.commit([change]) }
    #expect(try await SwiftDataStore(folder: folder).read() == before)
  }

  @Test(arguments: [("ZSTOREDGOAL", "state = 'other'"), ("ZSTOREDPROFILE", "age = 17")])
  func aWeighInNeverWritesOverWhatCannotBeRead(table: String, damage: String) async throws {
    let folder = newFolder()
    try await storeWithAGoal(in: folder)
    try damageRows(of: table, damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let before = try await store.read()
    let change = try TrackerChange.recordWeight(weighIn())
    await #expect(throws: StoreError.unreadableData) { try await store.commit([change]) }
    #expect(try await store.read() == before)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDWEIGHIN") == 0)
  }

  @Test func aWeightStillSavesWhenGrowthCannotBeRead() async throws {
    let folder = newFolder()
    try await storeWithAGoal(in: folder)
    try await SwiftDataStore(folder: folder).commit([.recordWeight(weighIn())])
    try damageRows(of: "ZSTOREDGROWTH", "points = -1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    try await store.commit([.recordWeight(weighIn(78))])
    let data = try await store.read()
    #expect(try data.weighIns.get().count == 2)
    #expect(try data.goal.get() == .active(savedGoal(), quarters: 2))
    #expect(data.growth == .failure(.unreadableData))
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGROWTH") == 1)
  }

  @Test(arguments: ["kilograms = NULL", "kilograms = -1", "month = 13", "loggedat = NULL"])
  func aBadWeighInIsReportedAndKeptAndTheNextStillSaves(damage: String) async throws {
    let folder = newFolder()
    try await storeWithAGoal(in: folder)
    try await SwiftDataStore(folder: folder).commit([.recordWeight(weighIn())])
    try damageRows(of: "ZSTOREDWEIGHIN", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    #expect(try await store.read().weighIns == .failure(.unreadableData))
    try await store.commit([.recordWeight(weighIn(79))])
    #expect(try await store.read().profile.get()?.profile.weight.kilograms == 79)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDWEIGHIN") == 2)
  }

  @Test(arguments: ["age = 17", "age = NULL", "gender = 'other'", "kilograms = 'x'"])
  @MainActor func unreadableDetailsCanBeEnteredAgain(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .saveProfile(saved())])
    try damageRows(of: "ZSTOREDPROFILE", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let model = GoalModel(log: TodayLog(clock: SystemClock()) { store })
    await model.refresh()
    #expect(model.state == .unreadableDetails(hasGoal: false))
    let profile = try saved().profile
    try await model.save(profile)
    let data = try await store.read()
    #expect(try data.profile.get()?.profile == profile)
    #expect(data.meals == [toast])
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDPROFILE") == 1)
  }

  @Test func aReplacementThatFailsToSaveKeepsTheOldRow() async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.saveProfile(saved())])
    try damageRows(of: "ZSTOREDPROFILE", "age = NULL", in: folder)
    try refuseToInsert(into: "ZSTOREDPROFILE", when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let changes = try [TrackerChange.replaceProfile(saved())]
    await #expect(throws: StoreError.cannotSave) { try await store.commit(changes) }
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDPROFILE") == 1)
  }

  /// One listed and then gone, as a temporary file of the database's may be.
  @Test func opensWhenAFileGoesBeforeItIsProtected() async throws {
    let folder = newFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data().write(to: folder.appending(path: "passing"))
    let asked = Asked()
    let store = try SwiftDataStore(
      folder: folder, files: RecordingFiles(asked, vanishing: "passing"))
    #expect(asked.byName[SwiftDataStore.fileName] == .complete)
    #expect(try await store.read() == TrackerData())
  }

  /// Only growth that cannot be read is passed over. Any other failure fails the whole save, so
  /// that the meal, its day and growth stay one.
  @Test func aMealIsNotSavedWithoutItsGrowthWhenReadingItFails() async throws {
    let folder = newFolder()
    _ = try SwiftDataStore(folder: folder)
    try run("DROP TABLE ZSTOREDDAY", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let toast = try meal("Toast")
    await #expect(throws: StoreError.cannotRead) { try await store.save(toast) }
    #expect(try rowsOnDisk(in: folder) == 0)
  }

  @Test func asksTheSameOfFilesInSubfolders() throws {
    let folder = newFolder()
    let inner = folder.appending(path: "outer/inner", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
    try Data().write(to: inner.appending(path: "large-value"))
    let asked = Asked()
    _ = try SwiftDataStore(folder: folder, files: RecordingFiles(asked))
    for name in ["outer", "inner", "large-value"] {
      #expect(asked.byName[name] == .complete, "\(name)")
    }
  }

  @Test func aSaveThatFailsPartWayChangesNothing() async throws {
    let folder = newFolder()
    let first = try meal("Toast")
    let last = try meal("Soup")
    try await SwiftDataStore(folder: folder).commit([.addMeal(first)])
    try refuseToInsert(into: "ZSTOREDMEAL", when: "NEW.ZNAME = 'Refused'", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let changes = try [TrackerChange.addMeal(meal("Jam")), .addMeal(meal("Refused"))]
    await #expect(throws: StoreError.cannotSave) { try await store.commit(changes) }
    #expect(try await store.read() == TrackerData(meals: [first]))
    // Nothing of the failed set may be carried into the next one.
    try await store.commit([.addMeal(last)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(meals: [first, last]))
  }

  @Test func aSaveThatFailsKeepsTheOldDetails() async throws {
    let folder = newFolder()
    let old = try saved()
    try await SwiftDataStore(folder: folder).commit([.saveProfile(old)])
    try refuseToInsert(into: "ZSTOREDPROFILE", when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    var new = old
    new.profile.activity = .mostlySitting
    let changes = [TrackerChange.saveProfile(new)]
    await #expect(throws: StoreError.cannotSave) { try await store.commit(changes) }
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(profile: .success(old)))
  }

  @Test func aChangeThatFailsToSaveKeepsTheOldMeal() async throws {
    let folder = newFolder()
    let old = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(old)])
    try refuseToInsert(into: "ZSTOREDMEAL", when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let new = try Meal(
      id: old.id, name: "Jam", energy: old.energy, day: old.day, loggedAt: old.loggedAt,
      type: old.type)
    await #expect(throws: StoreError.cannotSave) { try await store.change(new) }
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(meals: [old]))
  }

  @Test func deletingAMealLeavesEveryOtherRowAlone() async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let soup = try meal("Soup")
    let store = try SwiftDataStore(folder: folder)
    let changes = try [
      TrackerChange.addMeal(toast), .addMeal(soup), .saveProfile(saved()), firstGoal(),
      .saveUnit(.kilojoules),
    ]
    try await store.commit(changes)
    try await store.delete(toast)
    try await store.delete(toast)
    let expected = try TrackerData(
      meals: [soup], profile: .success(saved()),
      goal: .success(.active(savedGoal(), quarters: 0)), unit: .success(.kilojoules))
    #expect(try await SwiftDataStore(folder: folder).read() == expected)
    #expect(try rowsOnDisk(in: folder) == 1)
  }

  @Test(arguments: ["ZNAME = NULL", "ZNAME = ''", "ZMONTH = 13"])
  func anUnreadableMealIsNeverChangedOrDeleted(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let soup = try meal("Soup")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .addMeal(soup)])
    try run("UPDATE ZSTOREDMEAL SET \(damage) WHERE ZNAME = 'Soup'", in: folder)
    let store = try SwiftDataStore(folder: folder)
    await #expect(throws: StoreError.unreadableData) { try await store.change(soup) }
    await #expect(throws: StoreError.unreadableData) { try await store.delete(soup) }
    #expect(try rowsOnDisk(in: folder) == 2)
    // The others can still be deleted.
    try await store.delete(toast)
    #expect(try rowsOnDisk(in: folder) == 1)
  }

  @Test func aReplacedGoalIsKeptBesideTheNewOne() async throws {
    let folder = newFolder()
    let store = try SwiftDataStore(folder: folder)
    try await store.commit([firstGoal()])
    let other = try replacement()
    try await store.commit([other.change])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(goal: .success(.active(other.new, quarters: 0))))
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGOAL") == 2)
  }

  @Test(arguments: [
    "quarters = 4", "quarters = NULL", "startkilograms = 0", "goalkilograms = NULL",
    "targetkilojoules = 100", "state = 'other'", "state = NULL", "startkilograms = NULL",
    "targetkilojoules = NULL",
  ])
  func aBadGoalIsReportedAndKeptAndTheRestStillReads(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let changes = try [TrackerChange.addMeal(toast), .saveProfile(saved()), firstGoal()]
    try await SwiftDataStore(folder: folder).commit(changes)
    try damageRows(of: "ZSTOREDGOAL", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let data = try await store.read()
    let expected = try TrackerData(
      meals: [toast], profile: .success(saved()), goal: .failure(.unreadableData))
    #expect(data == expected)
    let again = try [firstGoal()]
    await #expect(throws: StoreError.unreadableData) { try await store.commit(again) }
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGOAL") == 1)
  }

  @Test func withNoRowTheUnitIsCaloriesAndTheSavedOneStaysOneRow() async throws {
    let folder = newFolder()
    let store = try SwiftDataStore(folder: folder)
    #expect(try await store.read().unit == .success(.calories))
    try await store.commit([.saveUnit(.kilojoules)])
    try await store.commit([.saveUnit(.kilojoules)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(unit: .success(.kilojoules)))
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDUNIT") == 1)
  }

  @Test(arguments: ["name = 'lb'", "name = NULL"])
  func aBadUnitIsReportedAndTheNextOneSavedTakesItsPlace(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .saveUnit(.kilojoules)])
    try damageRows(of: "ZSTOREDUNIT", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let data = try await store.read()
    #expect(data == TrackerData(meals: [toast], unit: .failure(.unreadableData)))
    // A display preference holds nothing to keep.
    try await store.commit([.saveUnit(.kilojoules)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(meals: [toast], unit: .success(.kilojoules)))
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDUNIT") == 1)
  }

  @Test @MainActor func withNoRowTheSwitchIsOffAndTheSavedOneStaysOneRow() async throws {
    let folder = newFolder()
    let store = try SwiftDataStore(folder: folder)
    #expect(try await store.requiresUnlock() == false)
    try await store.commit([.saveRequiresUnlock(false)])
    try await store.commit([.saveRequiresUnlock(true)])
    let reopened = try SwiftDataStore(folder: folder)
    #expect(try await reopened.requiresUnlock())
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDLOCK") == 1)
  }

  @Test(arguments: ["name = 'yes'", "name = NULL"])
  @MainActor func aBadSwitchLocksRatherThanBeingTakenForOff(damage: String) async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.saveRequiresUnlock(false)])
    try damageRows(of: "ZSTOREDLOCK", damage, in: folder)
    let store = try SwiftDataStore(folder: folder)
    await #expect(throws: StoreError.unreadableData) { try await store.requiresUnlock() }
    let log = TodayLog(clock: SystemClock()) { store }
    let keeper = AppLockKeeper(log: log, device: FaceIDUnlock())
    await keeper.read()
    #expect(keeper.lock.state == .locked)
    // It takes a new one, for after a check.
    try await store.commit([.saveRequiresUnlock(false)])
    #expect(try await store.requiresUnlock() == false)
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDLOCK") == 1)
  }

  @Test(arguments: [
    ("ZSTOREDUNIT", TrackerChange.saveUnit(.kilojoules)),
    ("ZSTOREDLOCK", .saveRequiresUnlock(true)),
  ])
  func aSaveThatFailsLeavesAnUnreadableSettingAsItWas(
    table: String, change: TrackerChange
  ) async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([change])
    try damageRows(of: table, "name = 'other'", in: folder)
    try refuseToInsert(into: table, when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    await #expect(throws: StoreError.cannotSave) { try await store.commit([change]) }
    #expect(try rowsOnDisk(in: folder, table: table) == 1)
    let reopened = try SwiftDataStore(folder: folder)
    if table == "ZSTOREDUNIT" {
      #expect(try await reopened.read().unit == .failure(.unreadableData))
    } else {
      await #expect(throws: StoreError.unreadableData) { try await reopened.requiresUnlock() }
    }
  }

  @Test func twoOpenGoalsAreRefusedAndBothKept() async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let store = try SwiftDataStore(folder: folder)
    try await store.commit([.addMeal(toast), firstGoal()])
    let context = ModelContext(store.container)
    let record = try #require(GoalRecord(.active(savedGoal(), quarters: 0)))
    context.insert(SwiftDataStore.StoredGoal(record))
    try context.save()
    let data = try await store.read()
    #expect(data == TrackerData(meals: [toast], goal: .failure(.unreadableData)))
    let changes = try [replacement().change]
    await #expect(throws: StoreError.unreadableData) { try await store.commit(changes) }
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDGOAL") == 2)
  }

  @Test func aGoalThatFailsToSaveLeavesTheOldOne() async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([firstGoal()])
    try refuseToInsert(into: "ZSTOREDGOAL", when: "1", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let other = try replacement()
    await #expect(throws: StoreError.cannotSave) { try await store.commit([other.change]) }
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(goal: .success(other.old)))
  }

  @Test func neverSyncsThroughICloud() throws {
    let store = try SwiftDataStore(folder: newFolder())
    let used = try #require(store.container.configurations.first)
    // The type cannot be compared, so its description is, after showing that the two differ.
    let off = String(reflecting: ModelConfiguration.CloudKitDatabase.none)
    #expect(off != String(reflecting: ModelConfiguration.CloudKitDatabase.automatic))
    #expect(String(reflecting: used.cloudKitDatabase) == off)
    #expect(used.cloudKitContainerIdentifier == nil)
  }

  // It saves to the app's own folder, which on a real iPhone holds real meals.
  #if targetEnvironment(simulator)
    @Test func livesInApplicationSupportAndIsBackedUp() async throws {
      #expect(SwiftDataStore.folder.deletingLastPathComponent() == .applicationSupportDirectory)
      let store = try SwiftDataStore()
      try await store.commit([.addMeal(meal("Toast"))])
      let names = try FileManager.default.contentsOfDirectory(atPath: path(SwiftDataStore.folder))
      let file = SwiftDataStore.fileName
      #expect(Set(names).isSuperset(of: [file, "\(file)-wal", "\(file)-shm"]))
      let inside = names.map { SwiftDataStore.folder.appending(path: $0) }
      for item in [.applicationSupportDirectory, SwiftDataStore.folder] + inside {
        let values = try item.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == false, "\(item.lastPathComponent)")
      }
    }
  #endif

  // Only what is asked for can be seen here. Whether a locked phone enforces it needs a real one.
  @Test(arguments: [false, true])
  func asksForEveryFileToBeUnreadableWhileThePhoneIsLocked(olderStore: Bool) throws {
    let folder = newFolder()
    if olderStore {
      try makeVersionOneStore(in: folder, holding: [meal("Toast")])
    }
    let asked = Asked()
    _ = try SwiftDataStore(folder: folder, files: RecordingFiles(asked))
    let file = SwiftDataStore.fileName
    for name in [folder.lastPathComponent, file, "\(file)-wal", "\(file)-shm"] {
      #expect(asked.byName[name] == .complete, "\(name)")
    }
  }

  @Test func aFileThatIsNotAStoreIsReportedAndLeftAsItWas() throws {
    let folder = newFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appending(path: SwiftDataStore.fileName)
    let contents = Data(String(repeating: "not a database ", count: 500).utf8)
    try contents.write(to: file)
    #expect(throws: StoreError.cannotOpen) { try SwiftDataStore(folder: folder) }
    #expect(try Data(contentsOf: file) == contents)
  }

  /// Rows that could not be entered now are still read, as the limits for entry may tighten.
  @Test func aMealSavedUnderLooserRulesStillReads() async throws {
    let folder = newFolder()
    let store = try SwiftDataStore(folder: folder)
    let context = ModelContext(store.container)
    let row = try SwiftDataStore.StoredMeal(meal("Soup"))
    // As a version before foods left it, with only a name and energy.
    row.foods = nil
    row.name = String(repeating: "a", count: 300)
    row.kilojoules = 100_000
    context.insert(row)
    try context.save()
    let data = try await store.read()
    #expect(data.meals.map(\.name.count) == [300])
    #expect(data.unreadableMeals.isEmpty)
  }

  /// One of each kind of column, missing or of another type. Core Data may read a value of the
  /// wrong type as some other value, so only what holds either way is asked of those.
  @Test(arguments: [
    "ZNAME = NULL", "ZKILOJOULES = NULL", "ZMONTH = NULL", "ZLOGGEDAT = NULL", "ZMEALID = NULL",
  ])
  func aMealWithAColumnMissingIsCountedAndTheOthersRead(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .addMeal(meal("Soup"))])
    try run("UPDATE ZSTOREDMEAL SET \(damage) WHERE ZNAME = 'Soup'", in: folder)
    let data = try await SwiftDataStore(folder: folder).read()
    #expect(data.meals == [toast])
    #expect(data.unreadableMeals.count == 1)
    #expect(try rowsOnDisk(in: folder) == 2)
  }

  /// So that it counts against that day alone, and is never shown as a meal of no energy.
  @Test(arguments: ["ZNAME = NULL", "ZKILOJOULES = NULL", "ZLOGGEDAT = NULL", "ZMEALID = NULL"])
  func aMealThatLostSomethingButItsDateKeepsTheDate(damage: String) async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.addMeal(meal("Soup"))])
    try run("UPDATE ZSTOREDMEAL SET \(damage)", in: folder)
    let data = try await SwiftDataStore(folder: folder).read()
    let day = try #require(LocalDay(year: 2027, month: 1, day: 2))
    #expect(data == TrackerData(unreadableMeals: [day]))
  }

  @Test(arguments: [
    "ZNAME = 12", "ZKILOJOULES = 'x'", "ZMONTH = 'x'", "ZLOGGEDAT = 'x'", "ZMEALID = 'x'",
  ])
  func aMealWithAColumnOfAnotherTypeHidesNoOther(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .addMeal(meal("Soup"))])
    try run("UPDATE ZSTOREDMEAL SET \(damage) WHERE ZNAME = 'Soup'", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let data = try await store.read()
    #expect(data.meals.contains(toast))
    #expect(data.meals.count + data.unreadableMeals.count == 2)
    try await store.save(meal("Jam"))
    #expect(try rowsOnDisk(in: folder) == 3)
  }

  @Test(arguments: ["no name", "negative energy", "too much energy", "no such month"])
  func aSavedRowThatFailsTheChecksIsReportedAndKept(damage: String) async throws {
    let store = try SwiftDataStore(folder: newFolder())
    try await store.commit([.addMeal(meal("Toast"))])
    let context = ModelContext(store.container)
    let row = try SwiftDataStore.StoredMeal(meal("Soup"))
    switch damage {
    case "no name": row.name = ""
    case "negative energy": row.kilojoules = -1
    case "too much energy": row.kilojoules = .max
    default: row.month = 13
    }
    context.insert(row)
    try context.save()
    let data = try await store.read()
    #expect(data.meals.map(\.name) == ["Toast"])
    #expect(data.unreadableMeals.count == 1)
    #expect(try context.fetchCount(FetchDescriptor<SwiftDataStore.StoredMeal>()) == 2)
  }

  @Test func aSavedRowWithNoNameIsReportedAndKept() async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.addMeal(meal("Toast"))])
    try run("UPDATE ZSTOREDMEAL SET ZNAME = NULL", in: folder)
    let data = try await SwiftDataStore(folder: folder).read()
    let day = try #require(LocalDay(year: 2027, month: 1, day: 2))
    #expect(data == TrackerData(unreadableMeals: [day]))
    #expect(try rowsOnDisk(in: folder) == 1)
  }
}

/// Meals saved with their type and foods, and those saved before.
@Suite struct SwiftDataStoreFoodsTests {
  @Test func aStoreFromBeforeFoodsOpensWithEveryMealUnchanged() async throws {
    let folder = newFolder()
    let meals = try mealsFromBeforeFoods()
    try makeVersionThreeStore(in: folder, holding: meals)
    let data = try await SwiftDataStore(folder: folder, timeZone: sydney).read()
    // One food each, with the old name and energy.
    #expect(data == TrackerData(meals: meals))
    #expect(
      data.meals.map { Array($0.name.unicodeScalars) }
        == meals.map { Array($0.name.unicodeScalars) })
    #expect(try rowsOnDisk(in: folder, table: withoutType) == 0)
    // The types were kept then, so another time zone changes none.
    let moved = try await SwiftDataStore(folder: folder, timeZone: .gmt).read()
    #expect(moved == data)
  }

  @Test func opensAndShowsEveryMealWhenTypesCannotBeWritten() async throws {
    let folder = newFolder()
    let meals = try mealsFromBeforeFoods()
    try makeVersionThreeStore(in: folder, holding: meals)
    _ = try SwiftDataStore(folder: folder, timeZone: sydney)
    try run("UPDATE ZSTOREDMEAL SET ZMEALTYPE = NULL", in: folder)
    try run(
      """
      CREATE TRIGGER refuse_update BEFORE UPDATE ON ZSTOREDMEAL
      BEGIN SELECT abs(-9223372036854775808); END
      """, in: folder)
    let data = try await SwiftDataStore(folder: folder, timeZone: sydney).read()
    #expect(data == TrackerData(meals: meals))
    #expect(try rowsOnDisk(in: folder, table: withoutType) == meals.count)
    // Kept at the next open that can.
    try run("DROP TRIGGER refuse_update", in: folder)
    _ = try SwiftDataStore(folder: folder, timeZone: sydney)
    #expect(try rowsOnDisk(in: folder, table: withoutType) == 0)
  }

  @Test(arguments: ["NULL", "'brunch'"])
  func aMealWithAMissingOrUnknownTypeIsKept(type: String) async throws {
    let folder = newFolder()
    let meals = try mealsFromBeforeFoods()
    try await SwiftDataStore(folder: folder).commit(meals.map { .addMeal($0) })
    try run("UPDATE ZSTOREDMEAL SET ZMEALTYPE = \(type)", in: folder)
    let data = try await SwiftDataStore(folder: folder, timeZone: sydney).read()
    #expect(data == TrackerData(meals: meals))
    // Only a missing one is filled in. An unknown one is left as it is.
    let kept = "ZSTOREDMEAL WHERE ZMEALTYPE = 'brunch'"
    #expect(try rowsOnDisk(in: folder, table: kept) == (type == "NULL" ? 0 : meals.count))
  }

  @Test(arguments: [
    "ZFOODS = X'00'", "ZFOODS = 'x'", "ZFOODS = substr(ZFOODS, 1, 20)",
    "ZFOODS = zeroblob(2000000)", "ZKILOJOULES = 999",
  ])
  func aMealWhoseFoodsCannotBeReadIsCountedAndKept(damage: String) async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let soup = try meal("Soup")
    try await SwiftDataStore(folder: folder).commit([.addMeal(toast), .addMeal(soup)])
    try run(
      "UPDATE ZSTOREDMEAL SET \(damage), ZMEALTYPE = NULL WHERE ZNAME = 'Soup'", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let data = try await store.read()
    #expect(data == TrackerData(meals: [toast], unreadableMeals: [soup.day]))
    await #expect(throws: StoreError.unreadableData) { try await store.change(soup) }
    await #expect(throws: StoreError.unreadableData) { try await store.delete(soup) }
    // Not even its type is written.
    #expect(try rowsOnDisk(in: folder, table: withoutType) == 1)
    #expect(try rowsOnDisk(in: folder) == 2)
  }

  /// The limits for entering may tighten, and a meal saved before still reads.
  @Test func foodsSavedUnderLooserRulesStillRead() async throws {
    let energy = try #require(Energy(kilojoules: 10_000))
    let day = try #require(LocalDay(year: 2027, month: 1, day: 2))
    let name = String(repeating: "a", count: 300)
    let food = try #require(MealFood.saved(name: name, amount: "", energy: energy))
    let loose = try #require(
      Meal.saved(
        id: UUID(), type: .lunch, foods: Array(repeating: food, count: 31),
        day: day, loggedAt: Date()))
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.addMeal(loose)])
    let data = try await SwiftDataStore(folder: folder).read()
    #expect(data == TrackerData(meals: [loose]))
  }
}

/// Saved meals in the phone's store. The shared contract covers what a sound one does.
@Suite struct SwiftDataStoreSavedMealTests {
  private let table = "ZSTOREDSAVEDMEAL"

  private func savedMeal(_ name: String) throws -> SavedMeal {
    let food = try MealFood(name: name, energy: #require(Energy(kilojoules: 500)))
    return try SavedMeal(
      name: name, foods: [food], lastUsed: Date(timeIntervalSince1970: 1_800_000_000))
  }

  /// A store that keeps "Toast" and "Soup", with the row of "Soup" then damaged.
  private func damaged(_ damage: String) async throws -> (
    folder: URL, toast: SavedMeal, soup: SavedMeal
  ) {
    let folder = newFolder()
    let toast = try savedMeal("Toast")
    let soup = try savedMeal("Soup")
    try await SwiftDataStore(folder: folder).commit(
      [.keepSavedMeal(toast), .keepSavedMeal(soup)])
    try run("UPDATE \(table) SET \(damage) WHERE ZNAME = 'Soup'", in: folder)
    return (folder, toast, soup)
  }

  @Test func aStoreFromBeforeSavedMealsOpensWithEverythingInIt() async throws {
    let folder = newFolder()
    let meals = try [meal("Toast"), meal("Crème brûlée")]
    let weighIn = try WeighIn(
      weight: #require(Weight(kilograms: 80)), at: Date(timeIntervalSince1970: 1_800_000_000.5),
      day: #require(LocalDay(year: 2027, month: 1, day: 2)))
    try makeVersionFourStore(in: folder, holding: meals, weighedIn: weighIn)
    let store = try SwiftDataStore(folder: folder)
    let expected = try TrackerData(
      meals: meals, profile: .success(saved()),
      goal: .success(.active(savedGoal(), quarters: 1)), unit: .success(.kilojoules),
      growth: .success(Growth().after(.milestone)), weighIns: .success([weighIn]))
    #expect(try await store.read() == expected)
    #expect(try await store.requiresUnlock())
    #expect(try rowsOnDisk(in: folder, table: "ZSTOREDDAY") == 1)
    let toast = try savedMeal("Toast")
    try await store.commit([.keepSavedMeal(toast)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened.savedMeals == .success([toast]))
    #expect(reopened.meals == expected.meals)
  }

  @Test(arguments: [
    "ZNAME = NULL", "ZNAME = ''", "ZFOODS = NULL", "ZLASTUSED = NULL", "ZSAVEDID = NULL",
  ])
  func oneThatCannotBeReadIsCountedAndHidesNoOther(damage: String) async throws {
    let held = try await damaged(damage)
    let data = try await SwiftDataStore(folder: held.folder).read()
    #expect(data == TrackerData(savedMeals: .success([held.toast]), unreadableSavedMeals: 1))
    #expect(try rowsOnDisk(in: held.folder, table: table) == 2)
  }

  @Test(arguments: ["ZNAME = NULL", "ZNAME = ''", "ZFOODS = NULL", "ZLASTUSED = NULL"])
  func oneThatCannotBeReadIsNeverWrittenOver(damage: String) async throws {
    let held = try await damaged(damage)
    let store = try SwiftDataStore(folder: held.folder)
    let changes = try [
      TrackerChange.changeSavedMeal(held.soup.renamed(to: "Broth")),
      .useSavedMeal(held.soup.id, at: Date()), .removeSavedMeal(held.soup.id),
    ]
    for change in changes {
      await #expect(throws: StoreError.unreadableData) { try await store.commit([change]) }
    }
    // Core Data counts each write of a row, and a row put in its place is a new one.
    let untouched = "\(table) WHERE Z_OPT = 1 AND Z_PK <= 2"
    #expect(try rowsOnDisk(in: held.folder, table: untouched) == 2)
    // The others can still be removed.
    try await store.remove(held.toast)
    #expect(try rowsOnDisk(in: held.folder, table: table) == 1)
  }

  @Test func aTableThatCannotBeReadStopsOnlyMyMeals() async throws {
    let folder = newFolder()
    let toast = try meal("Toast")
    let kept = try savedMeal("Soup")
    try await SwiftDataStore(folder: folder).commit(
      [.addMeal(toast), .saveProfile(saved()), .keepSavedMeal(kept)])
    try run("DROP TABLE \(table)", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let expected = try TrackerData(
      meals: [toast], profile: .success(saved()), savedMeals: .failure(.unreadableData))
    #expect(try await store.read() == expected)
    let changes = try [
      TrackerChange.keepSavedMeal(savedMeal("Jam")), .changeSavedMeal(kept),
      .useSavedMeal(kept.id, at: Date()), .removeSavedMeal(kept.id),
    ]
    for change in changes {
      await #expect(throws: StoreError.unreadableData) { try await store.commit([change]) }
    }
    // A meal is still saved, with what it earns.
    try await store.save(meal("Jam", day: 3))
    let data = try await store.read()
    #expect(data.meals.count == 2)
    #expect(try data.growth.get().points == 2)
  }

  @Test func onesThatCannotBeReadCountTowardsTheMost() async throws {
    let folder = newFolder()
    let full = try (1...Rules.mostSavedMeals).map { try savedMeal("Meal \($0)") }
    try await SwiftDataStore(folder: folder).commit(full.map(TrackerChange.keepSavedMeal))
    try run("UPDATE \(table) SET ZLASTUSED = NULL", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let extra = try TrackerChange.keepSavedMeal(savedMeal("One more"))
    await #expect(throws: StoreError.tooManySavedMeals) { try await store.commit([extra]) }
    #expect(try rowsOnDisk(in: folder, table: table) == Rules.mostSavedMeals)
  }

  @Test(arguments: ["INSERT", "UPDATE"])
  func aSaveThatFailsLeavesTheSavedMealsAndAddsNothing(refused: String) async throws {
    let folder = newFolder()
    let toast = try savedMeal("Toast")
    try await SwiftDataStore(folder: folder).commit([.keepSavedMeal(toast)])
    try run(
      """
      CREATE TRIGGER refuse BEFORE \(refused) ON \(table)
      BEGIN SELECT abs(-9223372036854775808); END
      """, in: folder)
    let store = try SwiftDataStore(folder: folder)
    let change: TrackerChange =
      try refused == "INSERT"
      ? .keepSavedMeal(savedMeal("Soup")) : .useSavedMeal(toast.id, at: Date())
    let changes = try [TrackerChange.addMeal(meal("Jam")), change]
    await #expect(throws: StoreError.cannotSave) { try await store.commit(changes) }
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(savedMeals: .success([toast])))
  }
}
