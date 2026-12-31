import Foundation
import Testing
import Tracking

@testable import ChillyBin

/// Reports the protection asked for here, as the simulator keeps none.
private final class ReportingFiles: FileManager {
  /// By file name. A file not named here is complete, and one mapped to nil has no protection.
  private let other: [String: FileProtectionType?]
  private let unreadable: String?

  init(_ other: [String: FileProtectionType?] = [:], unreadable: String? = nil) {
    self.other = other
    self.unreadable = unreadable
    super.init()
  }

  override func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
    let name = URL(filePath: path).lastPathComponent
    if name == unreadable { throw CocoaError(.fileReadNoPermission) }
    let protection = other[name] ?? .complete
    return protection.map { [.protectionKey: $0] } ?? [:]
  }
}

private let wal = SwiftDataStore.fileName + "-wal"

/// A folder holding the named files, which may be in subfolders.
private func folder(holding names: [String]) throws -> URL {
  let folder = newFolder()
  for name in names {
    let file = folder.appending(path: name)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data().write(to: file)
  }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

private func lines(
  _ names: [String], _ files: FileManager = ReportingFiles()
) throws -> [String] {
  ProtectionCheck.report(of: try folder(holding: names), using: files)
    .split(separator: "\n").map(String.init)
}

@Suite struct ProtectionCheckTests {
  private let store = SwiftDataStore.fileName

  @Test func isOKWhenTheFolderAndEveryFileAreComplete() throws {
    let said = try lines([store, wal, store + "-shm"])
    #expect(said.first == "Data protection: OK, all 4 items are complete")
    #expect(said.count == 5)
    #expect(said.contains("  \(wal): complete"))
  }

  @Test func isNotOKWhenOneIsWeaker() throws {
    let said = try lines(
      [store, wal], ReportingFiles([wal: .completeUntilFirstUserAuthentication]))
    #expect(said.first == "Data protection: NOT OK")
    #expect(said.contains("  \(wal): completeUntilFirstUserAuthentication"))
    #expect(said.contains("  \(store): complete"))
  }

  @Test(arguments: [FileProtectionType?.none, FileProtectionType.none])
  func isNotOKWhenOneHasNone(protection: FileProtectionType?) throws {
    let said = try lines([store, wal], ReportingFiles([wal: protection]))
    #expect(said.first == "Data protection: NOT OK")
    #expect(said.contains("  \(wal): none"))
  }

  @Test func isNotOKWhenOneCannotBeRead() throws {
    let said = try lines([store, wal], ReportingFiles(unreadable: wal))
    #expect(said.first == "Data protection: NOT OK")
    #expect(said.contains("  \(wal): unreadable"))
  }

  @Test(arguments: [[], ["\(SwiftDataStore.fileName)-wal"]])
  func isNotOKWithoutTheStoreFile(names: [String]) throws {
    let said = try lines(names)
    #expect(said.first == "Data protection: NOT OK, \(store) is missing")
    #expect(said.count == names.count + 2)
  }

  @Test func isNotOKWhenTheFolderCannotBeListed() {
    #expect(
      ProtectionCheck.report(of: newFolder(), using: ReportingFiles())
        == "Data protection: NOT OK, the files can't be listed")
  }

  @Test func namesFilesWithoutTheirPaths() throws {
    let said = try lines([store, "outer/inner/large-value"])
    #expect(said.contains("  large-value: complete"))
    #expect(!said.joined().contains("/"))
  }

  @Test func isOKOnlyWithTheStoreAndNothingButCompleteProtection() {
    #expect(
      checkProperty { random in
        let items = (0..<Int.random(in: 0...5, using: &random)).map { _ in
          ProtectionCheck.Item(
            name: [store, wal, "large-value"].randomElement(using: &random)!,
            protection: ["complete", "complete", "complete", "none", "unreadable"]
              .randomElement(using: &random)!)
        }
        let said = ProtectionCheck.report(of: items).split(separator: "\n")
        let isOK =
          items.contains { $0.name == store } && items.allSatisfy { $0.protection == "complete" }
        return said.first?.hasPrefix("Data protection: OK") == isOK
          && said.dropFirst().map(String.init) == items.map { "  \($0.name): \($0.protection)" }
      })
  }

  @Test func theWatchedStoreSaysSoOnlyAfterACommitThatWorks() async throws {
    let folder = newFolder()
    let commits = Commits()
    let watched = CommitWatch(store: try SwiftDataStore(folder: folder)) { commits.add() }
    _ = try await watched.read()
    #expect(commits.count == 0)
    try await watched.commit([])
    #expect(commits.count == 1)
    let toast = try #require(Energy(kilojoules: 1000))
    let meal = try Meal(name: "Toast", energy: toast, clock: SystemClock(), type: .snack)
    try await watched.commit([.addMeal(meal)])
    await #expect(throws: StoreError.alreadySaved) {
      try await watched.commit([.addMeal(meal)])
    }
    #expect(commits.count == 2)
    #expect(try await watched.read().meals == [meal])
  }
}

private final class Commits: @unchecked Sendable {
  private(set) var count = 0

  func add() { count += 1 }
}
