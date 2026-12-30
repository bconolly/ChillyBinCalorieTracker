import Foundation
import TestSupport
import Testing
import Tracking

private let start = instant("2026-12-29T01:00:00Z")

private func after(_ events: [AppLock.Event], from lock: AppLock = AppLock()) -> AppLock {
  events.reduce(into: lock) { $0.handle($1) }
}

private let locked = after([.read(.success(true))])
private let unlocked = after([.checked(succeeded: true)], from: locked)

/// Both clocks run together unless `elapsed` says what really passed.
private func moment(_ wall: TimeInterval, elapsed: TimeInterval? = nil) -> AppLock.Moment {
  AppLock.Moment(wall: start + wall, elapsed: .seconds(elapsed ?? max(wall, 0)))
}

private func left(_ seconds: TimeInterval = 0, toBackground: Bool = true) -> AppLock.Event {
  .left(at: moment(seconds), toBackground: toBackground)
}

private func returned(_ seconds: TimeInterval, elapsed: TimeInterval? = nil) -> AppLock.Event {
  .returned(at: moment(seconds, elapsed: elapsed))
}

private func randomEvent(_ random: inout SeededGenerator) -> AppLock.Event {
  let seconds = Double(Int.random(in: -100...200, using: &random))
  let flag = Bool.random(using: &random)
  return switch Int.random(in: 0..<6, using: &random) {
  case 0:
    .read(
      [.success(true), .success(false), .failure(.unreadableData), .failure(.cannotOpen)]
        .randomElement(using: &random)!)
  case 1: .asked
  case 2: .checked(succeeded: flag)
  case 3: .switched(isOn: flag)
  case 4: left(seconds, toBackground: flag)
  default: returned(seconds)
  }
}

struct AppLockTests {
  @Test func coversEverythingUntilTheSettingIsRead() {
    let lock = AppLock()
    #expect(lock.state == .unread)
    #expect(lock.isCovered && !lock.hasBeenOpen && !lock.shouldAsk)
  }

  @Test(arguments: [
    (Result<Bool, StoreError>.success(true), AppLock.State.locked),
    (.success(false), .off), (.failure(.unreadableData), .locked),
    (.failure(.cannotOpen), .unreadable), (.failure(.cannotRead), .unreadable),
  ])
  func startsAsTheSavedSettingSays(read: Result<Bool, StoreError>, state: AppLock.State) {
    let lock = after([.read(read)])
    #expect(lock.state == state)
    #expect(lock.isCovered == (state != .off))
    #expect(lock.hasBeenOpen == (state == .off))
  }

  @Test func aSettingThatCouldNotBeReadCanBeReadLater() {
    let failed = after([.read(.failure(.cannotOpen))])
    #expect(after([.read(.success(true))], from: failed).state == .locked)
  }

  @Test func asksOnceForEachTimeItIsLocked() {
    #expect(locked.shouldAsk)
    let cancelled = after(
      [.asked, left(toBackground: false), .checked(succeeded: false)], from: locked)
    #expect(after([returned(1)], from: cancelled).state == .locked)
    #expect(!after([returned(1)], from: cancelled).shouldAsk)
    #expect(after([left(), returned(1)], from: cancelled).shouldAsk)
  }

  @Test(arguments: [(59.0, false), (60.0, false), (60.001, true), (-1.0, true)])
  func locksAfterOverAMinuteAway(seconds: TimeInterval, locks: Bool) {
    let back = after([left(toBackground: false), left(5), returned(seconds)], from: unlocked)
    #expect(back.state == (locks ? .locked : .unlocked))
    #expect(back.shouldAsk == locks)
  }

  @Test(arguments: [(1.0, 61.0), (0.0, 3600.0), (59.0, 60.001)])
  func aClockSetBackToJustAfterLeavingStillLocks(wall: TimeInterval, elapsed: TimeInterval) {
    let back = after([left(), returned(wall, elapsed: elapsed)], from: unlocked)
    #expect(back.state == .locked)
  }

  @Test func showsContentsOnlyWithACoverOverThemWhileItCovers() {
    #expect(!locked.showsContents(coverAttached: true))
    let relocked = after([left(), returned(61)], from: unlocked)
    #expect(relocked.showsContents(coverAttached: true))
    #expect(!relocked.showsContents(coverAttached: false))
    #expect(unlocked.showsContents(coverAttached: false))
  }

  @Test func saysWhatMayBeReadAndSwitched() {
    #expect(AppLock().needsReading)
    #expect(after([.read(.failure(.cannotRead))]).needsReading)
    #expect(!locked.needsReading)
    let off = after([.read(.success(false))])
    #expect(off.canSwitch(to: true) && !off.canSwitch(to: false))
    #expect(unlocked.canSwitch(to: false) && !unlocked.canSwitch(to: true))
    #expect(!locked.canSwitch(to: true) && !locked.canSwitch(to: false))
  }

  @Test func theCheckItselfNeverLocksAgain() {
    let prompt: [AppLock.Event] = [.asked, left(toBackground: false)]
    for end in [
      [.checked(succeeded: true), returned(300)], [returned(300), .checked(succeeded: true)],
    ] {
      let lock = after(prompt + end, from: locked)
      #expect(lock.state == .unlocked && !lock.isCovered)
    }
  }

  @Test func aCheckThatEndsInTheBackgroundStaysCoveredAndIsStillTimed() {
    let lock = after([.asked, left(), .checked(succeeded: true)], from: locked)
    #expect(lock.isCovered)
    #expect(after([returned(61)], from: lock).state == .locked)
  }

  @Test func isCoveredWheneverItIsNotInFrontAndTheSwitchIsOn() {
    #expect(!unlocked.isCovered)
    #expect(after([left(toBackground: false)], from: unlocked).isCovered)
    let off = after([.read(.success(false)), left()])
    #expect(!off.isCovered)
    #expect(after([returned(3600)], from: off).state == .off)
  }

  @Test func theSwitchTurnsItOnUnlockedAndOffOnlyOnceUnlocked() {
    let off = after([.read(.success(false))])
    #expect(after([.switched(isOn: true)], from: off).state == .unlocked)
    #expect(after([.switched(isOn: false)], from: unlocked).state == .off)
    #expect(after([.switched(isOn: false)], from: locked).state == .locked)
  }

  @Test func onlyASuccessfulCheckUnlocks() {
    #expect(
      checkProperty { random in
        var lock = AppLock()
        for _ in 0..<40 {
          let before = lock.state
          let event = randomEvent(&random)
          lock.handle(event)
          // Locked is only left for unlocked, and only by a successful check.
          if before == .locked && lock.state != .locked {
            guard lock.state == .unlocked, event == .checked(succeeded: true) else { return false }
          }
          // Nothing unread or unreadable is opened by anything but the saved setting saying off.
          if (before == .unread || before == .unreadable) && lock.state == .unlocked {
            return false
          }
        }
        return true
      })
  }

  @Test func overAMinuteAwayOrAClockMovedBackwardsLocks() {
    #expect(
      checkProperty { random in
        func seconds(from lowest: Double) -> Double {
          let edges = [lowest, 0, 59.999, 60, 60.001]
          return Bool.random(using: &random)
            ? edges.randomElement(using: &random)!
            : Double.random(in: lowest...100_000, using: &random)
        }
        let wall = seconds(from: -100_000)
        let elapsed = seconds(from: 0)
        var events = [left(toBackground: .random(using: &random))]
        // Leaving further, which the app is told of after it first left, does not start the count
        // again.
        if Bool.random(using: &random) {
          events.append(left(.random(in: 0...50, using: &random)))
        }
        events.append(returned(wall, elapsed: elapsed))
        let locks = wall < 0 || wall > 60 || elapsed > 60
        return after(events, from: unlocked).state == (locks ? .locked : .unlocked)
      })
  }
}
