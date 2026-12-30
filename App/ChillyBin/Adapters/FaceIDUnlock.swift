import LocalAuthentication
import Tracking

/// Face ID, with the iPhone passcode where that fails or is not there. Each call has a context of
/// its own, so that an earlier success is never used again.
struct FaceIDUnlock: DeviceUnlock {
  private static let policy = LAPolicy.deviceOwnerAuthentication

  func canCheck() async -> Bool {
    LAContext().canEvaluatePolicy(Self.policy, error: nil)
  }

  func check() async -> Bool {
    let context = LAContext()
    let passed = try? await context.evaluatePolicy(
      Self.policy, localizedReason: "Check that it's you.")
    return passed == true
  }
}
