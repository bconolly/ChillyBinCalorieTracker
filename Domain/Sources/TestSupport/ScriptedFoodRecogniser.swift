import Foundation
import Tracking

/// The `FoodRecogniser` for tests. Each picture takes the next answer, and is found unreadable
/// when there is none.
public actor ScriptedFoodRecogniser: FoodRecogniser {
  private var answers: [[SeenFood]]

  public init(_ answers: [[SeenFood]] = []) {
    self.answers = answers
  }

  public func foods(in picture: Data) throws -> [SeenFood] {
    guard !answers.isEmpty else { throw UnreadablePicture() }
    return answers.removeFirst()
  }
}
