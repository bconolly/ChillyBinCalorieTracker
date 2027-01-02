import Foundation
import Synchronization

public enum CameraState: Equatable, Sendable {
  case ready
  /// Access was refused, or the phone does not allow it.
  case refused
  /// There is no camera, or something else has it.
  case unavailable
}

/// Gets one photo from the camera.
public protocol PhotoSource: Sendable {
  /// The camera's state once it is known, then each change, asking for access first where that
  /// has not been asked. The camera runs only until this is no longer listened to.
  func states() -> AsyncStream<CameraState>

  /// A still photo as the bytes of an image file, which say which way is up. Nothing is stored.
  /// `captured` is called when the shot is taken and the file is still being made.
  func photo(captured: @escaping @Sendable () -> Void) async throws -> Data
}

/// For a source to say that a shot is captured: once at most, and not once the photo has been
/// given up on.
public final class ShotSignal: Sendable {
  private let waiting: Mutex<(@Sendable () -> Void)?>

  public init(_ captured: @escaping @Sendable () -> Void) {
    waiting = Mutex(captured)
  }

  public func captured() {
    tell { $0?() }
  }

  public func giveUp() {
    tell { _ in }
  }

  /// Under the lock, so that nothing is said once `giveUp` has returned.
  private func tell(_ say: ((@Sendable () -> Void)?) -> Void) {
    waiting.withLock {
      say($0)
      $0 = nil
    }
  }
}
