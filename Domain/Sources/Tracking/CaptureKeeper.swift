import FamilySharing
import Foundation
import Observation

/// Takes one photo, and says what the capture screen shows meanwhile.
@MainActor @Observable public final class CaptureKeeper {
  public enum Phase: Equatable, Sendable {
    /// The camera has not said yet, as while the person is asked for access.
    case starting
    case ready, refused, unavailable, taking
    /// The shot is captured and its file is still being made.
    case finishing
    case taken(Data)
  }

  /// Set when the last try gave no photo.
  public private(set) var failed = false
  private var camera: CameraState?
  /// The photo on its way, by which try it is.
  private var shot: (number: Int, isCaptured: Bool)?
  private var tries = 0
  private var picture: Data?
  private let source: any PhotoSource
  private let limit: TimeLimit

  public init(source: any PhotoSource, limit: TimeLimit = TimeLimit(Rules.photoTakingLimit)) {
    self.source = source
    self.limit = limit
  }

  public var phase: Phase {
    if let picture { return .taken(picture) }
    if let shot { return shot.isCaptured ? .finishing : .taking }
    return switch camera {
    case nil: .starting
    case .ready: .ready
    case .refused: .refused
    case .unavailable: .unavailable
    }
  }

  /// No more once there is a picture, until it is to be taken again.
  public var needsCamera: Bool { picture == nil }

  /// Runs the camera until cancelled.
  public func watch() async {
    guard needsCamera else { return }
    // What it last said may no longer hold.
    camera = nil
    failed = false
    for await state in source.states() {
      // The last try says nothing once the camera has stopped or come back.
      if state != camera { failed = false }
      camera = state
    }
  }

  /// Lets go of the picture's bytes once they have been used. It stays taken.
  public func dropPicture() {
    if picture != nil { picture = Data() }
  }

  /// Back to the camera for another picture.
  public func retake() {
    picture = nil
    camera = nil
  }

  /// Does nothing unless the camera is ready, so that a second tap takes no second photo.
  public func take() async {
    guard phase == .ready else { return }
    tries += 1
    let number = tries
    // Before the first wait, so that a second call finds it.
    shot = (number, false)
    defer { shot = nil }
    failed = false
    // By its number, so that one said late, of an earlier try, changes nothing.
    let captured: @Sendable () -> Void = { Task { @MainActor in self.noteCaptured(number) } }
    do {
      picture = try await limit.run(thenAllowing: Rules.photoFileLimit) { [source] reached in
        try await source.photo {
          reached()
          captured()
        }
      }
    } catch {
      failed = true
    }
  }

  private func noteCaptured(_ number: Int) {
    if shot?.number == number { shot?.isCaptured = true }
  }
}
