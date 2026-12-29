import Foundation
import SwiftData
import Tracking

/// The `TrackerStore` on the phone.
actor SwiftDataStore: TrackerStore {
  static let folder = URL.applicationSupportDirectory.appending(
    path: "Store", directoryHint: .isDirectory)
  static let fileName = "tracker.store"

  nonisolated let container: ModelContainer

  init(folder: URL = SwiftDataStore.folder) throws(StoreError) {
    do {
      container = try ModelContainer(
        for: StoredMeal.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    } catch {
      throw .cannotOpen
    }
  }

  func read() throws(StoreError) -> TrackerData { TrackerData() }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {}
}

extension SwiftDataStore {
  // A later version adds to this one through the plan, so that an older store opens with all of it.
  enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [StoredMeal.self] }

    @Model final class StoredMeal {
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

  typealias StoredMeal = SchemaV1.StoredMeal
}
