import Foundation
import Tracking

/// The `Clock` on the phone, which follows it when it changes zone.
struct SystemClock: Tracking.Clock {
  var now: Date { Date() }
  var timeZone: TimeZone { .autoupdatingCurrent }
}
