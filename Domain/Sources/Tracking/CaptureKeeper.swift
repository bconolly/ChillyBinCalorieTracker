import FamilySharing
import Foundation
import Observation

/// Takes one photo, and says what the capture screen shows meanwhile.
@MainActor @Observable public final class CaptureKeeper {
  public enum Phase: Equatable, Sendable {
    /// The camera has not said yet, as while the person is asked for access.
    case starting
    case ready, refused, unavailable, taking
    case taken(Data)
  }

  /// Set when the last try gave no photo.
  public private(set) var failed = false
  private var camera: CameraState?
  private var isTaking = false
  private var picture: Data?
  private let source: any PhotoSource
  private let limit: TimeLimit

  public init(source: any PhotoSource, limit: TimeLimit = TimeLimit(Rules.photoTakingLimit)) {
    self.source = source
    self.limit = limit
  }

  public var phase: Phase {
    if let picture { return .taken(picture) }
    if isTaking { return .taking }
    return switch camera {
    case nil: .starting
    case .ready: .ready
    case .refused: .refused
    case .unavailable: .unavailable
    }
  }

  /// No more once there is a picture, so that only one is ever read at a time.
  public var needsCamera: Bool { picture == nil }

  /// Runs the camera until cancelled.
  public func watch() async {
    guard needsCamera else { return }
    // What it last said may no longer hold.
    camera = nil
    for await state in source.states() { camera = state }
  }

  /// Does nothing unless the camera is ready, so that a second tap takes no second photo.
  public func take() async {
    guard phase == .ready else { return }
    // Before the first wait, so that a second call finds it.
    isTaking = true
    defer { isTaking = false }
    failed = false
    do {
      picture = try await limit.run { [source] in try await source.photo() }
    } catch {
      failed = true
    }
  }
}
