import Foundation
import TestSupport
import Testing
import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

/// A store whose switch can be read or not, and saved or not.
private actor SwitchStore: TrackerStore {
  private(set) var saved: Result<Bool, StoreError>
  private let refusesToSave: Bool
  private(set) var dataReads = 0

  init(_ saved: Result<Bool, StoreError> = .success(false), refusesToSave: Bool = false) {
    self.saved = saved
    self.refusesToSave = refusesToSave
  }

  func set(_ new: Result<Bool, StoreError>) { saved = new }

  func read() -> TrackerData {
    dataReads += 1
    return TrackerData()
  }

  func requiresUnlock() throws(StoreError) -> Bool { try saved.get() }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {
    guard !refusesToSave else { throw .cannotSave }
    for case .saveRequiresUnlock(let isOn) in changes { saved = .success(isOn) }
  }
}

/// Its first `canCheck` does not answer until released, so that another call can arrive meanwhile.
private actor SlowUnlock: DeviceUnlock {
  private(set) var asked = 0
  private(set) var checks = 0
  private var held: CheckedContinuation<Void, Never>?

  func canCheck() async -> Bool {
    asked += 1
    if asked == 1 { await withCheckedContinuation { held = $0 } }
    return true
  }

  func release() { held?.resume() }

  func check() -> Bool {
    checks += 1
    return true
  }
}

@MainActor private func keeper(
  _ store: SwitchStore, _ device: any DeviceUnlock, clock: any Clock = noon
) async -> AppLockKeeper {
  let keeper = AppLockKeeper(log: TodayLog(clock: clock) { store }, device: device)
  await keeper.read()
  return keeper
}

@MainActor struct AppLockKeeperTests {
  @Test func asksOnceThenWaitsForTheButton() async {
    let store = SwitchStore(.success(true))
    let device = ScriptedUnlock([false, true])
    let lock = await keeper(store, device)
    await lock.ask()
    await lock.ask()
    #expect(lock.lock.state == .locked)
    #expect(await device.checks == 1)
    await lock.unlock()
    #expect(lock.lock.state == .unlocked)
    // Nothing saved is read to decide whether to show it.
    #expect(await store.dataReads == 0)
  }

  @Test func withNoPasscodeItStaysLockedAndSaysSoUntilOneIsSet() async {
    let device = ScriptedUnlock([true], hasPasscode: false)
    let lock = await keeper(SwitchStore(.success(true)), device)
    await lock.ask()
    #expect(lock.lock.state == .locked && lock.hasNoPasscode && !lock.lock.shouldAsk)
    #expect(await device.checks == 0)
    await device.setPasscode(true)
    await lock.unlock()
    #expect(lock.lock.state == .unlocked && !lock.hasNoPasscode)
  }

  @Test(arguments: [StoreError.cannotOpen, .cannotRead])
  func aStoreThatFailsShowsNothingUntilItReads(error: StoreError) async {
    let store = SwitchStore(.failure(error))
    let lock = await keeper(store, ScriptedUnlock())
    #expect(lock.lock.state == .unreadable && lock.lock.isCovered)
    await store.set(.success(false))
    await lock.read()
    #expect(lock.lock.state == .off)
  }

  @Test func theSwitchIsSavedOnlyAfterACheckThatSucceeds() async {
    let store = SwitchStore()
    let lock = await keeper(store, ScriptedUnlock([false, true, false, true]))
    #expect(await lock.setRequired(true) == nil)
    #expect(await store.saved == .success(false))
    #expect(await lock.setRequired(true) == nil)
    #expect(await store.saved == .success(true))
    #expect(lock.lock.state == .unlocked)
    #expect(await lock.setRequired(false) == nil)
    #expect(await store.saved == .success(true))
    #expect(lock.lock.state == .unlocked)
    #expect(await lock.setRequired(false) == nil)
    #expect(await store.saved == .success(false))
    #expect(lock.lock.state == .off)
  }

  @Test func theSwitchCannotBeTurnedOnWithNoPasscode() async {
    let store = SwitchStore()
    let lock = await keeper(store, ScriptedUnlock([true], hasPasscode: false))
    #expect(await lock.setRequired(true) == .noPasscode)
    #expect(await store.saved == .success(false))
    #expect(lock.lock.state == .off)
  }

  @Test func aSwitchThatDoesNotSaveStaysAsItWas() async {
    let store = SwitchStore(refusesToSave: true)
    let lock = await keeper(store, ScriptedUnlock([true]))
    #expect(await lock.setRequired(true) == .notSaved)
    #expect(lock.lock.state == .off)
  }

  @Test func theSwitchDoesNothingWhileLocked() async {
    let device = ScriptedUnlock([true])
    let lock = await keeper(SwitchStore(.success(true)), device)
    #expect(await lock.setRequired(false) == nil)
    #expect(lock.lock.state == .locked)
    #expect(await device.checks == 0)
  }

  @Test(arguments: [false, true])
  func aSecondCallMadeWhileTheFirstWaitsDoesNotReachTheDevice(switching: Bool) async {
    let device = SlowUnlock()
    let lock = await keeper(SwitchStore(.success(!switching)), device)
    let call = { @MainActor in
      if switching { _ = await lock.setRequired(true) } else { await lock.unlock() }
    }
    let first = Task { await call() }
    while await device.asked == 0 { await Task.yield() }
    await call()
    await device.release()
    await first.value
    #expect(await device.checks == 1)
    #expect(!lock.isChecking)
  }

  @Test func aClockSetBackWhileAwayStillLocks() async {
    let clock = MovingClock()
    let lock = await keeper(SwitchStore(.success(true)), ScriptedUnlock([true]), clock: clock)
    await lock.ask()
    lock.left(toBackground: true)
    // Ten minutes pass, and the clock is put back to a second after the app was left.
    clock.now += 1
    clock.elapsed += .seconds(600)
    lock.returned()
    #expect(lock.lock.state == .locked)
  }

  @Test func timesTimeAwayByTheClock() async {
    let store = SwitchStore(.success(true))
    let lock = await keeper(store, ScriptedUnlock([true]))
    await lock.ask()
    var changes = 0
    lock.onChange = { changes += 1 }
    lock.left(toBackground: true)
    #expect(lock.lock.isCovered)
    lock.returned()
    #expect(lock.lock.state == .unlocked && !lock.lock.isCovered)
    #expect(changes == 2)
  }
}
