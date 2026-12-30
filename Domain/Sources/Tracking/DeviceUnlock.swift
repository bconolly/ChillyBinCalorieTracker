/// The phone checking that it is its owner holding it.
public protocol DeviceUnlock: Sendable {
  /// False when the phone has no way to check, as with no passcode set.
  func canCheck() async -> Bool
  /// Asks now. False when the check fails or is cancelled.
  func check() async -> Bool
}
