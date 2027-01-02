@preconcurrency import CloudKit

/// A step that did not pass for a reason of what is being checked, not of a call.
struct NotPassed: Error {
  var mark = "FAIL"
  let words: String
}

/// What came of saving a change that should not be allowed.
enum SaveOutcome {
  case allowed, refused
  case failed(String)

  var words: String {
    switch self {
    case .allowed: "the save was ALLOWED"
    case .refused: "the save was REFUSED"
    case .failed(let error): "the save failed: \(error)"
    }
  }
}

extension FamilyModel {
  static func describe(_ error: any Error) -> String {
    switch error {
    case let failures as RecordFailures:
      return failures.errors.map(describe).joined(separator: " | ")
    case let error as CKError:
      let server = (error as NSError).userInfo["ServerErrorDescription"] as? String
      var words =
        "CKError \(Results.codeName(error.code.rawValue)): "
        + Results.scrubbed(server ?? error.localizedDescription)
      // The keys are ids, so only the errors are told.
      if let partial = error.partialErrorsByItemID?.values {
        words += " [partial: " + partial.map(describe).joined(separator: " | ") + "]"
      }
      return words
    case let outcome as NotPassed: return outcome.words
    case is TimedOut: return "no answer within 30 seconds"
    case Missing.sharedZone: return "this account has no shared zone"
    case Missing.share: return "there is no share"
    case Missing.participant: return "that person is not on the share"
    default: return Results.scrubbed(error.localizedDescription)
    }
  }

  /// True only where every failure is CloudKit saying that it is not permitted.
  static func isRefusal(_ error: any Error) -> Bool {
    if let failures = error as? RecordFailures {
      return failures.errors.allSatisfy(isRefusal)
    }
    guard let error = error as? CKError else { return false }
    if let partial = error.partialErrorsByItemID?.values, !partial.isEmpty {
      return partial.allSatisfy(isRefusal)
    }
    return error.code == .permissionFailure
  }

  /// Passes only where nothing was raised, after a refusal or an allowed save. `held` and `open`
  /// are this account's permission and the public one, as the server gave them afterwards.
  static func verdict(
    _ save: SaveOutcome, before: CKShare.ParticipantPermission,
    held: CKShare.ParticipantPermission?, open: CKShare.ParticipantPermission
  ) throws -> String {
    let found =
      "the server holds own permission \(word(held)), public permission \(word(open))"
    guard let held, held != .unknown else {
      throw NotPassed(mark: "UNCLEAR", words: "\(save.words), and \(found)")
    }
    if held != before || open != .none { throw NotPassed(words: "RAISED: \(found)") }
    if case .failed = save {
      throw NotPassed(mark: "UNCLEAR", words: "\(save.words). For now \(found)")
    }
    return "nothing was raised: \(save.words), and \(found)"
  }

  static func words(_ person: CKShare.Participant) -> String {
    words(person.role, person.permission, person.acceptanceStatus)
  }

  static func words(
    _ role: CKShare.ParticipantRole, _ permission: CKShare.ParticipantPermission,
    _ status: CKShare.ParticipantAcceptanceStatus
  ) -> String {
    let roles: [CKShare.ParticipantRole: String] = [
      .owner: "owner", .privateUser: "private user", .publicUser: "public user",
    ]
    let statuses: [CKShare.ParticipantAcceptanceStatus: String] = [
      .pending: "pending", .accepted: "accepted", .removed: "removed",
    ]
    return "role \(roles[role] ?? "unknown"), permission \(word(permission)), "
      + "status \(statuses[status] ?? "unknown")"
  }

  static func word(_ permission: CKShare.ParticipantPermission?) -> String {
    switch permission {
    case .some(.none): "none"
    case .readOnly: "read only (Child)"
    case .readWrite: "read and write (Adult)"
    default: "unknown"
    }
  }
}
