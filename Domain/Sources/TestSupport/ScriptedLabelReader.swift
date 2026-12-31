import Foundation
import Tracking

/// The `LabelTextReader` for tests. Each read takes the next answer, and finds the picture
/// unreadable when there is none.
public actor ScriptedLabelReader: LabelTextReader {
  public private(set) var pictures: [Data] = []
  private var answers: [[LabelPiece]]

  public init(_ answers: [[LabelPiece]] = []) {
    self.answers = answers
  }

  public func read(_ picture: Data) throws -> [LabelPiece] {
    pictures.append(picture)
    guard !answers.isEmpty else { throw UnreadablePicture() }
    return answers.removeFirst()
  }
}
