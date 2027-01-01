import Foundation
import Tracking

/// The `LabelTextReader` for tests. Each read, whatever its detail, takes the next answer, and
/// finds the picture unreadable when there is none.
public actor ScriptedLabelReader: LabelTextReader {
  public private(set) var pictures: [Data] = []
  public private(set) var details: [LabelTextDetail] = []
  private var answers: [Result<[LabelPiece], any Error>]

  public init(_ answers: [[LabelPiece]] = []) {
    self.answers = answers.map { .success($0) }
  }

  public init(results: [Result<[LabelPiece], any Error>]) {
    answers = results
  }

  public func read(_ picture: Data, detail: LabelTextDetail) throws -> [LabelPiece] {
    pictures.append(picture)
    details.append(detail)
    guard !answers.isEmpty else { throw UnreadablePicture() }
    return try answers.removeFirst().get()
  }
}
