@preconcurrency import CloudKit
import Observation

/// One person's place on the share, as the owner's list shows it.
struct Person: Identifiable {
  let id: String
  let words: String
}

enum Missing: Error {
  case sharedZone, share, participant
}

/// A save that failed record by record, or a refusal that came back inside one.
struct RecordFailures: Error {
  let errors: [any Error]
}

/// Every step the buttons take. Nothing is printed, and only `log` records what happened.
@MainActor
@Observable
final class FamilyModel {
  static let shared = FamilyModel()
  private static let containerID = "iCloud.io.bconolly.chillybin.familytest"
  private static let zoneName = "Family"

  private(set) var lines: [String] = []
  private var unfinished = 0
  private var last: Task<Void, Never>?
  var busy: Bool { unfinished > 0 }
  private(set) var people: [Person] = []
  private(set) var childLink: URL?
  private(set) var adultLink: URL?
  /// This account's role and permission on a share it accepted, as CloudKit last gave them.
  private(set) var standing = "not read yet"

  private let container = CKContainer(identifier: containerID)
  private var owned: CKDatabase { container.privateCloudDatabase }
  private var joined: CKDatabase { container.sharedCloudDatabase }
  private let zoneID = CKRecordZone.ID(zoneName: zoneName)
  /// Kept after removal, so that a read then shows CloudKit's error.
  private var joinedZone: CKRecordZone.ID?

  // MARK: Owner

  func start() {
    run("Start") { [self] in
      if (try? await share(in: owned, zoneID)) != nil {
        return "already started. Use Delete everything first"
      }
      _ = try await owned.save(CKRecordZone(zoneID: zoneID))
      let sprig = record("Snapshot", "sprig")
      sprig["level"] = 3
      sprig["name"] = "Test Sprig"
      // A cheer of the owner's, so that the record type is there before a member tries one.
      let cheer = record("Cheer", "first-cheer")
      cheer["level"] = 3
      try await save([sprig, cheer], in: owned)
      let share = CKShare(recordZoneID: zoneID)
      share.publicPermission = .none
      for permission in [CKShare.ParticipantPermission.readOnly, .readWrite] {
        let person = CKShare.Participant.oneTimeURLParticipant()
        person.permission = permission
        share.addParticipant(person)
      }
      try await save([share], in: owned)
      return "zone, made-up record and share saved. " + (try await list())
    }
  }

  func refresh() {
    run("Refresh") { [self] in try await list() }
  }

  func remove(_ id: String) {
    run("Remove") { [self] in
      let share = try await share(in: owned, zoneID)
      guard let person = share.participants.first(where: { $0.participantID == id }) else {
        throw Missing.participant
      }
      let which = Self.words(person)
      share.removeParticipant(person)
      try await save([share], in: owned)
      return "removed \(which), and the save worked. " + (try await list())
    }
  }

  func deleteEverything() {
    run("Delete everything") { [self] in
      _ = try await owned.deleteRecordZone(withID: zoneID)
      (people, childLink, adultLink) = ([], nil, nil)
      return "the zone is gone"
    }
  }

  /// Reads the share afresh, and with it the people and any link not yet used.
  private func list() async throws -> String {
    let share = try await share(in: owned, zoneID)
    let others = share.participants.filter { $0.role != .owner }
    people = others.map { Person(id: $0.participantID, words: Self.words($0)) }
    for person in others {
      guard let link = share.oneTimeURL(for: person.participantID) else { continue }
      if person.permission == .readOnly { childLink = link } else { adultLink = link }
    }
    return "\(others.count) on the share: " + people.map(\.words).joined(separator: "; ")
  }

  // MARK: Member

  func accept(_ metadata: CKShare.Metadata) {
    run("Accept") { [self] in
      let offered = Self.words(
        metadata.participantRole, metadata.participantPermission, metadata.participantStatus)
      log(
        "INFO", "Link opened",
        "for this container: "
          + "\(metadata.containerIdentifier == Self.containerID), offered as \(offered)")
      _ = try await container.accept(metadata)
      joinedZone = metadata.share.recordID.zoneID
      UserDefaults.standard.set(true, forKey: "accepted")
      return "accepted. " + (try await myStanding())
    }
  }

  func read() {
    run("Read") { [self] in
      let zone = try await sharedZone()
      let sprig = try await joined.record(for: CKRecord.ID(recordName: "sprig", zoneID: zone))
      let level = sprig["level"] as? Int ?? -1
      return "read the made-up record, level \(level). " + (try await myStanding())
    }
  }

  func writeCheer() {
    run("Write a cheer") { [self] in
      let zone = try await sharedZone()
      // Nil once removed, and the write is still tried.
      let permission = try? await myShare().currentUserParticipant?.permission
      let cheer = CKRecord(recordType: "Cheer", recordID: CKRecord.ID(zoneID: zone))
      cheer["level"] = 3
      do {
        try await save([cheer], in: joined)
      } catch {
        // Only a plain refusal counts. Any other failure proves nothing either way.
        guard permission == .readOnly, Self.isRefusal(error) else { throw error }
        return "REFUSED by the server, as it should be for read only: \(Self.describe(error))"
      }
      guard permission == .readWrite else {
        throw Unwanted(words: "ALLOWED, though this account is not read and write")
      }
      return "allowed, as it should be for read and write"
    }
  }

  func becomeAdult() {
    tryToRaise("Raise own permission") { $0.currentUserParticipant?.permission = .readWrite }
  }

  func openToAll() {
    tryToRaise("Raise public permission") { $0.publicPermission = .readWrite }
  }

  /// Changes the share, saves it, and judges by what the server then holds.
  private func tryToRaise(_ name: String, _ change: @escaping @MainActor (CKShare) -> Void) {
    run(name) { [self] in
      let share = try await myShare()
      let before = share.currentUserParticipant?.permission
      change(share)
      do {
        try await save([share], in: joined)
        log("INFO", name, "the save was ALLOWED")
      } catch {
        log("INFO", name, "the save was refused or failed: \(Self.describe(error))")
      }
      let held = try await myShare()
      let now = held.currentUserParticipant?.permission
      let found =
        "the server holds own permission \(Self.word(now)), "
        + "public permission \(Self.word(held.publicPermission))"
      if now != before || held.publicPermission != .none { throw Unwanted(words: found) }
      return "nothing was raised: \(found)"
    }
  }

  private func myShare() async throws -> CKShare {
    try await share(in: joined, try await sharedZone())
  }

  private func myStanding() async throws -> String {
    guard let me = try await myShare().currentUserParticipant else { throw Missing.participant }
    standing = Self.words(me)
    return "This account: \(standing)"
  }

  private func sharedZone() async throws -> CKRecordZone.ID {
    if let joinedZone { return joinedZone }
    let zones = try await joined.allRecordZones()
    guard let zone = zones.first(where: { $0.zoneID.zoneName == Self.zoneName }) else {
      throw Missing.sharedZone
    }
    joinedZone = zone.zoneID
    return zone.zoneID
  }

  // MARK: Shared

  func checkAccount() {
    run("iCloud account") { [self] in
      let status = try await container.accountStatus()
      guard status == .available else {
        throw Unwanted(words: "not available, status \(status.rawValue)")
      }
      return "available"
    }
  }

  private func record(_ type: String, _ name: String) -> CKRecord {
    CKRecord(recordType: type, recordID: CKRecord.ID(recordName: name, zoneID: zoneID))
  }

  private func share(in database: CKDatabase, _ zone: CKRecordZone.ID) async throws -> CKShare {
    let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone)
    guard let share = try await database.record(for: id) as? CKShare else { throw Missing.share }
    return share
  }

  private func save(_ records: [CKRecord], in database: CKDatabase) async throws {
    let (saved, _) = try await database.modifyRecords(
      saving: records, deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
    let errors = saved.values.compactMap { result -> (any Error)? in
      if case .failure(let error) = result { error } else { nil }
    }
    if !errors.isEmpty { throw RecordFailures(errors: errors) }
  }

  /// One step at a time, ended within 30 seconds, with its outcome logged. A step waits its
  /// turn, so that a link opened while another is going is not lost.
  private func run(_ name: String, _ work: @escaping @MainActor () async throws -> String) {
    unfinished += 1
    last = Task { [previous = last] in
      await previous?.value
      do { log("PASS", name, try await within30Seconds(work)) } catch {
        log("FAIL", name, Self.describe(error))
      }
      unfinished -= 1
    }
  }

  private func log(_ mark: String, _ step: String, _ words: String) {
    lines.append("\(mark) \(step): \(words)")
  }
}
