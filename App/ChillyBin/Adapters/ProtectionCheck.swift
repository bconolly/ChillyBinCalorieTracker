#if DEBUG
  import Foundation
  import Tracking

  /// What iOS says it applied to the store's files, read back to be looked at in Xcode's console.
  /// It names files and their protection only, and changes nothing.
  enum ProtectionCheck {
    struct Item {
      let name: String
      /// Such as "complete" or "none".
      let protection: String
    }

    static func report(of folder: URL, using files: FileManager = .default) -> String {
      guard let found = try? files.folderAndItems(at: folder) else {
        return "Data protection: NOT OK, the files can't be listed"
      }
      return report(
        of: found.map { Item(name: $0.lastPathComponent, protection: protection($0, files)) })
    }

    /// The verdict, then a line for each item. It is OK only when the store's file is there and
    /// every item is complete.
    static func report(of items: [Item]) -> String {
      let verdict: String
      if !items.contains(where: { $0.name == SwiftDataStore.fileName }) {
        verdict = "NOT OK, \(SwiftDataStore.fileName) is missing"
      } else if items.allSatisfy({ $0.protection == "complete" }) {
        verdict = "OK, all \(items.count) items are complete"
      } else {
        verdict = "NOT OK"
      }
      let lines = items.map { "  \($0.name): \($0.protection)" }
      return (["Data protection: \(verdict)"] + lines).joined(separator: "\n")
    }

    private static func protection(_ item: URL, _ files: FileManager) -> String {
      guard let attributes = try? files.attributesOfItem(atPath: item.path(percentEncoded: false))
      else { return "unreadable" }
      guard let value = attributes[.protectionKey] else { return "none" }
      guard let type = value as? FileProtectionType else { return "unreadable" }
      // "NSFileProtectionComplete" is said as "complete".
      let name = type.rawValue.replacing("NSFileProtection", with: "")
      return name.prefix(1).lowercased() + name.dropFirst()
    }
  }

  /// A store that says when a set of changes has been saved, and is otherwise the one it holds.
  struct CommitWatch: TrackerStore {
    let store: any TrackerStore
    let committed: @Sendable () -> Void

    func read() async throws(StoreError) -> TrackerData {
      try await store.read()
    }

    func requiresUnlock() async throws(StoreError) -> Bool {
      try await store.requiresUnlock()
    }

    func commit(_ changes: [TrackerChange]) async throws(StoreError) {
      try await store.commit(changes)
      committed()
    }
  }
#endif
