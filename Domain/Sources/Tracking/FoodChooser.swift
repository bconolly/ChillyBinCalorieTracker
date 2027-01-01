import Foundation

/// Says which of a list of foods one seen in a picture is likeliest to be.
public protocol FoodChooser: Sendable {
  /// The likeliest of `choices` for the food called `name` in the picture, the likeliest first.
  /// The answer is untrusted: it may hold repeats or anything at all. Throws as a
  /// `FoodRecogniser` does.
  func likeliest(of choices: [String], for name: String, in picture: Data) async throws -> [String]
}
