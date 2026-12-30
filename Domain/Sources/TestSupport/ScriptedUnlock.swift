import Tracking

/// The `DeviceUnlock` for tests. Each check takes the next answer, and fails when there is none.
public actor ScriptedUnlock: DeviceUnlock {
  public private(set) var checks = 0
  private var answers: [Bool]
  private var hasPasscode: Bool

  public init(_ answers: [Bool] = [], hasPasscode: Bool = true) {
    self.answers = answers
    self.hasPasscode = hasPasscode
  }

  public func setPasscode(_ isSet: Bool) {
    hasPasscode = isSet
  }

  public func canCheck() -> Bool { hasPasscode }

  public func check() -> Bool {
    checks += 1
    return answers.isEmpty ? false : answers.removeFirst()
  }
}
