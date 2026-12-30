import Foundation
import SwiftData
import Tracking

/// The `TrackerStore` on the phone.
actor SwiftDataStore: TrackerStore {
  static let folder = URL.applicationSupportDirectory.appending(
    path: "Store", directoryHint: .isDirectory)
  static let fileName = "tracker.store"

  nonisolated let container: ModelContainer

  /// Never deletes or replaces what it cannot open.
  /// `files` is for tests to see what is asked of it, as the simulator keeps no file protection.
  init(folder: URL = SwiftDataStore.folder, files: FileManager = .default) throws(StoreError) {
    do {
      try files.createDirectory(at: folder, withIntermediateDirectories: true)
      let schema = Schema(versionedSchema: SchemaV2.self)
      // Left to itself, SwiftData syncs through iCloud once the app is allowed to use it.
      let configuration = ModelConfiguration(
        schema: schema, url: folder.appending(path: Self.fileName), cloudKitDatabase: .none)
      container = try ModelContainer(
        for: schema, migrationPlan: Plan.self, configurations: [configuration])
      try Self.lockAway(folder, using: files)
    } catch {
      throw .cannotOpen
    }
  }

  func read() throws(StoreError) -> TrackerData {
    // The rows are only good while their context lasts.
    let context = ModelContext(container)
    let rows: [StoredMeal]
    let saved: Int
    do {
      let all = FetchDescriptor<StoredMeal>()
      rows = try context.fetch(all)
      saved = try context.fetchCount(all)
    } catch { throw .cannotRead }
    // A row with a required value missing is left out of a fetch without an error.
    guard rows.count == saved else { throw .unreadableData }
    var meals: [Meal] = []
    for row in rows {
      meals.append(try row.meal())
    }
    let profile: Result<SavedProfile?, StoreError>
    do {
      profile = .success(try Self.savedProfile(in: context)?.saved)
    } catch {
      profile = .failure(error)
    }
    return TrackerData(meals: meals, profile: profile)
  }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {
    // A context of its own, dropped if anything fails, so that no part of a set is saved later.
    let context = ModelContext(container)
    context.autosaveEnabled = false
    // Only the last of a set is written, so that there is never more than one row.
    var profile: SavedProfile?
    do {
      for change in changes {
        switch change {
        case .addMeal(let meal):
          let id = meal.id
          let same = FetchDescriptor<StoredMeal>(predicate: #Predicate { $0.mealID == id })
          guard try context.fetchCount(same) == 0 else { throw StoreError.alreadySaved }
          context.insert(StoredMeal(meal))
        case .saveProfile(let saved):
          profile = saved
        }
      }
      if let profile {
        // Reading first refuses to write over details that cannot be read.
        if let row = try Self.savedProfile(in: context)?.row {
          row.take(ProfileRecord(profile))
        } else {
          context.insert(StoredProfile(ProfileRecord(profile)))
        }
      }
      try context.save()
    } catch let refusal as StoreError {
      throw refusal
    } catch {
      throw .cannotSave
    }
  }

  /// The one row of details and what it says, or nil when none is saved.
  private static func savedProfile(in context: ModelContext) throws(StoreError)
    -> (row: StoredProfile, saved: SavedProfile)?
  {
    let rows: [StoredProfile]
    let count: Int
    do {
      let all = FetchDescriptor<StoredProfile>()
      rows = try context.fetch(all)
      count = try context.fetchCount(all)
    } catch { throw .cannotRead }
    // As for meals, a row with a value missing is left out of a fetch.
    guard rows.count == count, count <= 1 else { throw .unreadableData }
    guard let row = rows.first else { return nil }
    return (row, try row.record.checked())
  }

  /// Makes the files unreadable while the phone is locked. SwiftData has no setting for it, and
  /// the files it makes are readable from the first unlock on.
  private static func lockAway(_ folder: URL, using files: FileManager) throws {
    let inside = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    for item in [folder] + inside {
      try files.setAttributes(
        [.protectionKey: FileProtectionType.complete],
        ofItemAtPath: item.path(percentEncoded: false))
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

  /// Adds the person's details. Recording later weigh-ins can add to it in the same way.
  enum SchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [StoredMeal.self, StoredProfile.self] }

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
  }

  typealias StoredMeal = SchemaV1.StoredMeal
  typealias StoredProfile = SchemaV2.StoredProfile

  enum Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    static var stages: [MigrationStage] {
      [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)]
    }
  }
}

extension SwiftDataStore.StoredProfile {
  var record: ProfileRecord {
    ProfileRecord(
      age: age, centimetres: centimetres, gender: gender, kilograms: kilograms,
      activity: activity, year: year, month: month, day: day)
  }

  fileprivate func take(_ record: ProfileRecord) {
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

extension SwiftDataStore.StoredMeal {
  /// Saved rows pass the same checks as new meals.
  fileprivate func meal() throws(StoreError) -> Meal {
    guard let day = LocalDay(year: year, month: month, day: self.day),
      let energy = Energy(kilojoules: kilojoules),
      let meal = try? Meal(id: mealID, name: name, energy: energy, day: day, loggedAt: loggedAt)
    else { throw .unreadableData }
    return meal
  }
}
