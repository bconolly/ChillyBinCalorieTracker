import Observation

/// Runs the lock: reads the switch, asks the phone to check its owner and saves a moved switch.
@MainActor @Observable public final class AppLockKeeper {
  /// Why the switch did not move. A check that fails or is cancelled is not one.
  public enum SwitchProblem: Equatable, Sendable {
    case noPasscode, notSaved
  }

  public private(set) var lock = AppLock() {
    didSet { onChange?() }
  }
  public private(set) var isChecking = false
  /// Set when the last try to unlock found that the phone has no passcode.
  public private(set) var hasNoPasscode = false
  /// For what has to follow the lock at once, without waiting for a screen to be drawn.
  @ObservationIgnored public var onChange: (@MainActor () -> Void)?
  private let log: TodayLog
  private let device: any DeviceUnlock

  public init(log: TodayLog, device: any DeviceUnlock) {
    self.log = log
    self.device = device
  }

  /// Does nothing once the switch is known.
  public func read() async {
    guard lock.state == .unread || lock.state == .unreadable else { return }
    do throws(StoreError) {
      lock.handle(.read(.success(try await log.requiresUnlock())))
    } catch {
      lock.handle(.read(.failure(error)))
    }
  }

  /// Asks unprompted, only the first time since it locked.
  public func ask() async {
    if lock.shouldAsk { await unlock() }
  }

  public func unlock() async {
    guard lock.state == .locked, !isChecking else { return }
    // Marked first, so that nothing asks a second time while the phone is being looked at.
    lock.handle(.asked)
    hasNoPasscode = !(await device.canCheck())
    if !hasNoPasscode { _ = await check() }
  }

  public func setRequired(_ isOn: Bool) async -> SwitchProblem? {
    guard lock.state == (isOn ? .off : .unlocked), !isChecking else { return nil }
    guard await device.canCheck() else { return .noPasscode }
    guard await check() else { return nil }
    do {
      try await log.save(requiresUnlock: isOn)
    } catch {
      return .notSaved
    }
    lock.handle(.switched(isOn: isOn))
    return nil
  }

  public func left(toBackground: Bool) {
    lock.handle(.left(at: log.clock.now, toBackground: toBackground))
  }

  public func returned() {
    lock.handle(.returned(at: log.clock.now))
  }

  private func check() async -> Bool {
    isChecking = true
    defer { isChecking = false }
    lock.handle(.asked)
    let succeeded = await device.check()
    lock.handle(.checked(succeeded: succeeded))
    return succeeded
  }
}
