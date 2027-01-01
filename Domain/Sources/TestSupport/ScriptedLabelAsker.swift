import Foundation
import Tracking

/// The `LabelAsker` for tests. Each question takes the next answer, and the model is found
/// unavailable when there is none.
public actor ScriptedLabelAsker: LabelAsker {
  public private(set) var pictures: [Data] = []
  public private(set) var crops: [LabelCrop] = []
  private var answers: [Result<LabelAnswer, any Error>]

  public init(_ answers: [Result<LabelAnswer, any Error>] = []) {
    self.answers = answers
  }

  public func answer(for picture: Data, within crop: LabelCrop) throws -> LabelAnswer {
    pictures.append(picture)
    crops.append(crop)
    guard !answers.isEmpty else { throw RecogniserUnavailable() }
    return try answers.removeFirst().get()
  }
}
