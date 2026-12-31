import Foundation
import Tracking

/// The `PhotoSource` for tests. The test says the camera's state through `camera`, and each photo
/// takes the next answer, which is a failure when there is none.
public actor ScriptedPhotoSource: PhotoSource {
  public enum Answer: Sendable {
    case picture(Data)
    case failure
    /// Not answered until `release`.
    case held
  }

  private struct NoPhoto: Error {}

  public private(set) var photos = 0
  private var answers: [Answer]
  private var waiting: CheckedContinuation<Data, Never>?
  private nonisolated let said = Said()

  public init(_ answers: [Answer] = []) {
    self.answers = answers
  }

  public nonisolated var camera: AsyncStream<CameraState>.Continuation { said.camera }

  public nonisolated func states() -> AsyncStream<CameraState> { said.stream }

  /// A new stream, for listening again once the last has ended.
  public nonisolated func reopen() { said.reopen() }

  public func photo() async throws -> Data {
    photos += 1
    switch answers.isEmpty ? .failure : answers.removeFirst() {
    case .picture(let data): return data
    case .failure: throw NoPhoto()
    case .held: return await withCheckedContinuation { waiting = $0 }
    }
  }

  public func release(_ data: Data) {
    waiting?.resume(returning: data)
    waiting = nil
  }
}

/// The stream of states, which is read and replaced only from the one test that scripts it.
private final class Said: @unchecked Sendable {
  private(set) var stream: AsyncStream<CameraState>
  private(set) var camera: AsyncStream<CameraState>.Continuation

  init() {
    (stream, camera) = AsyncStream.makeStream()
  }

  func reopen() {
    (stream, camera) = AsyncStream.makeStream()
  }
}
