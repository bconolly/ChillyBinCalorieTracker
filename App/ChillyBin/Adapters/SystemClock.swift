import Foundation
import Tracking

/// The `Clock` on the phone, which follows it when it changes zone.
struct SystemClock: Tracking.Clock {
  private static let start = ContinuousClock.now

  var now: Date { Date() }
  var timeZone: TimeZone { .autoupdatingCurrent }
  // Not `SuspendingClock` or the system uptime, which stop while the phone sleeps.
  var elapsed: Duration { ContinuousClock.now - Self.start }
}
