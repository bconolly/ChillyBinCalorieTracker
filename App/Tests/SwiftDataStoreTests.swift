import Foundation
import SQLite3
import SwiftData
import Testing
import Tracking

@testable import ChillyBin

private func newFolder() -> URL {
  URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

private func meal(_ name: String) throws -> Meal {
  let day = try #require(LocalDay(year: 2027, month: 1, day: 2))
  let energy = try #require(Energy(kilojoules: 1000))
  return try Meal(id: UUID(), name: name, energy: energy, day: day, loggedAt: Date())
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

  init(_ asked: Asked) {
    self.asked = asked
    super.init()
  }

  override func setAttributes(
    _ attributes: [FileAttributeKey: Any], ofItemAtPath path: String
  ) throws {
    let name = URL(filePath: path).lastPathComponent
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

private func rowsOnDisk(in folder: URL) throws -> Int {
  try withDatabase(in: folder) { database in
    var query: OpaquePointer?
    defer { sqlite3_finalize(query) }
    let count = "SELECT COUNT(*) FROM ZSTOREDMEAL"
    try #require(sqlite3_prepare_v2(database, count, -1, &query, nil) == SQLITE_OK)
    try #require(sqlite3_step(query) == SQLITE_ROW)
    return Int(sqlite3_column_int(query, 0))
  }
}

/// A save that fails part way through. It is an arithmetic error, as Core Data stops the app on a
/// broken constraint, which this store has none of.
private func refuseToInsert(named name: String, in folder: URL) throws {
  let trigger = """
    CREATE TRIGGER refuse BEFORE INSERT ON ZSTOREDMEAL WHEN NEW.ZNAME = '\(name)'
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

  @Test func aSaveThatFailsPartWayChangesNothing() async throws {
    let folder = newFolder()
    let first = try meal("Toast")
    let last = try meal("Soup")
    try await SwiftDataStore(folder: folder).commit([.addMeal(first)])
    try refuseToInsert(named: "Refused", in: folder)
    let store = try SwiftDataStore(folder: folder)
    let changes = try [TrackerChange.addMeal(meal("Jam")), .addMeal(meal("Refused"))]
    await #expect(throws: StoreError.cannotSave) { try await store.commit(changes) }
    #expect(try await store.read() == TrackerData(meals: [first]))
    // Nothing of the failed set may be carried into the next one.
    try await store.commit([.addMeal(last)])
    let reopened = try await SwiftDataStore(folder: folder).read()
    #expect(reopened == TrackerData(meals: [first, last]))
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
  @Test func asksForEveryFileToBeUnreadableWhileThePhoneIsLocked() throws {
    let folder = newFolder()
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
    await #expect(throws: StoreError.unreadableData) { try await store.read() }
    #expect(try context.fetchCount(FetchDescriptor<SwiftDataStore.StoredMeal>()) == 2)
  }

  @Test func aSavedRowWithNoNameIsReportedAndKept() async throws {
    let folder = newFolder()
    try await SwiftDataStore(folder: folder).commit([.addMeal(meal("Toast"))])
    try run("UPDATE ZSTOREDMEAL SET ZNAME = NULL", in: folder)
    let store = try SwiftDataStore(folder: folder)
    await #expect(throws: StoreError.unreadableData) { try await store.read() }
    #expect(try rowsOnDisk(in: folder) == 1)
  }
}
