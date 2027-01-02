import Foundation
import Tracking

/// The `FoodChooser` for tests. Each question takes the next answer, and the model is found
/// unavailable when there is none.
public actor ScriptedFoodChooser: FoodChooser {
  public private(set) var names: [String] = []
  public private(set) var offered: [[String]] = []
  public private(set) var pictures: [Data] = []
  private var answers: [Result<[String], any Error>]

  public init(_ answers: [Result<[String], any Error>] = []) {
    self.answers = answers
  }

  public func likeliest(of choices: [String], for name: String, in picture: Data) throws -> [String]
  {
    names.append(name)
    offered.append(choices)
    pictures.append(picture)
    guard !answers.isEmpty else { throw RecogniserUnavailable() }
    return try answers.removeFirst().get()
  }
}
