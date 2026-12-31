import Foundation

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
  func photo() async throws -> Data
}
