import Foundation

/// The wording of the results. Nothing here may carry a link, a name or an id.
enum Results {
  /// CloudKit's codes by number, as the framework prints only the number.
  private static let codes = [
    1: "internalError", 2: "partialFailure", 3: "networkUnavailable", 4: "networkFailure",
    5: "badContainer", 6: "serviceUnavailable", 7: "requestRateLimited", 8: "missingEntitlement",
    9: "notAuthenticated", 10: "permissionFailure", 11: "unknownItem", 12: "invalidArguments",
    14: "serverRecordChanged", 15: "serverRejectedRequest", 19: "constraintViolation",
    20: "operationCancelled", 22: "batchRequestFailed", 23: "zoneBusy", 24: "badDatabase",
    25: "quotaExceeded", 26: "zoneNotFound", 27: "limitExceeded", 28: "userDeletedZone",
    29: "tooManyParticipants", 30: "alreadyShared", 31: "referenceViolation",
    32: "managedAccountRestricted", 33: "participantMayNeedVerification",
    34: "serverResponseLost", 36: "accountTemporarilyUnavailable",
  ]

  static func codeName(_ code: Int) -> String {
    "\(codes[code] ?? "code") (\(code))"
  }

  /// A server's description can quote what must not be logged, so links, addresses and anything
  /// shaped like an id or a phone number are taken out.
  static func scrubbed(_ text: String) -> String {
    let secrets = [
      "[A-Za-z][A-Za-z0-9+.-]*://[^\\s\"'<>]+",
      "[^\\s\"'<>(),=:]+@[^\\s\"'<>(),=:]+",
      "_[0-9A-Fa-f]{8,}",
      "(?=[A-Za-z0-9_-]*[0-9])[A-Za-z0-9_-]{16,}",
      "\\+?[0-9][0-9 ()-]{6,}[0-9]",
    ]
    return secrets.reduce(text) {
      $0.replacingOccurrences(of: $1, with: "[removed]", options: .regularExpression)
    }
  }
}

struct TimedOut: Error {}

/// Gives up on `work` after 30 seconds, whether or not it heeds being cancelled.
@MainActor
func within30Seconds<T>(_ work: @escaping @MainActor () async throws -> T) async throws -> T {
  var result: Result<T, any Error>?
  let call = Task { @MainActor in
    do { result = .success(try await work()) } catch { result = .failure(error) }
  }
  let end = ContinuousClock.now + .seconds(30)
  while result == nil {
    guard ContinuousClock.now < end else {
      call.cancel()
      throw TimedOut()
    }
    try await Task.sleep(for: .milliseconds(100))
  }
  guard let result else { throw TimedOut() }
  return try result.get()
}
