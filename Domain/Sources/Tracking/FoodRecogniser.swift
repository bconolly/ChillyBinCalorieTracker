import Foundation

/// One food a recogniser says it sees. Untrusted until it has been through `SeenFoods`.
public struct SeenFood: Hashable, Sendable {
  public let name: String
  public let grams: Int

  public init(name: String, grams: Int) {
    self.name = name
    self.grams = grams
  }
}

/// The recogniser cannot be used, for example on a phone without the model.
public struct RecogniserUnavailable: Error, Equatable {
  public init() {}
}

/// Says which foods are in a picture.
public protocol FoodRecogniser: Sendable {
  /// The foods in a picture given as the bytes of an image file, the way up it was taken. Empty
  /// when it sees none. Throws `UnreadablePicture` when the bytes are not a picture, `TimedOut`
  /// when it takes too long, and `RecogniserUnavailable` when it cannot be asked.
  func foods(in picture: Data) async throws -> [SeenFood]
}

/// A recogniser's answer, cut to the limits. Nothing else of an answer is used.
public struct SeenFoods: Equatable, Sendable {
  public struct Food: Equatable, Sendable {
    /// Plain text, as a meal would keep it.
    public let name: String
    /// Whether words were lost to the limit on names, so that the rest cannot be trusted to say
    /// what the food is.
    public let isCut: Bool
    public fileprivate(set) var grams: Int
  }

  public let foods: [Food]

  /// A food with no usable name is dropped. One named again, in any letter case, has its grams
  /// added to the first, unless words were lost from either name. Grams are held to the range, and
  /// only the first names are kept.
  public init(_ answer: [SeenFood]) {
    var foods: [Food] = []
    var places: [String: Int] = [:]
    for seen in answer.prefix(Rules.mostAnswerEntries) {
      let scalars = seen.name.unicodeScalars
      let start = scalars.prefix(Rules.mostAnswerNameScalars)
      let (name, isCut) = Meal.cutName(
        from: String(String.UnicodeScalarView(start)), longest: Rules.longestSeenName)
      guard !name.isEmpty else { continue }
      let grams = Rules.seenGrams.holding(seen.grams)
      let isLost = isCut || start.endIndex != scalars.endIndex
      // A cut name may have been any food, so nothing is added to it or from it.
      let key = isLost ? nil : name.lowercased()
      if let key, let place = places[key] {
        foods[place].grams = Rules.seenGrams.holding(foods[place].grams + grams)
      } else if foods.count < Rules.mostFoodsSeen {
        if let key { places[key] = foods.count }
        foods.append(Food(name: name, isCut: isLost, grams: grams))
      }
    }
    self.foods = foods
  }
}
