import Foundation

/// One food a recogniser says it sees. Untrusted until it has been through `SeenFoods`.
public struct SeenFood: Hashable, Sendable {
  public let name: String
  /// How many pieces or ordinary serves of it there are.
  public let count: Int
  /// For a kind of dish gathered from its parts, the whole list as it was before. Empty for any
  /// other food.
  var ungathered: [SeenFood] = []

  public init(name: String, count: Int) {
    self.name = name
    self.count = count
  }

  /// A model's list, which is dropped where it says the photo shows no food or drink, as it may
  /// list some all the same. Where its menu name for the main item is a dish, the dish's parts
  /// are listed as that one dish, as `Dishes.whole` does, and a food named with what is listed
  /// beside it as `Dishes.withoutSides` does.
  public static func listed(
    _ foods: [SeenFood], showsFoodOrDrink: Bool, menuName: String? = nil
  ) -> [SeenFood] {
    guard showsFoodOrDrink else { return [] }
    let apart = Dishes.withoutSides(foods)
    return menuName.map { Dishes.whole(apart, menuName: $0) } ?? apart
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
    public fileprivate(set) var count: Int
    /// As `SeenFood.ungathered`.
    var ungathered: [SeenFood] = []
  }

  public let foods: [Food]

  /// A food with no usable name is dropped. One named again, in any letter case, keeps the larger
  /// count, unless words were lost from either name. Counts are not added, as the model lists
  /// again what it has already counted. Each is held to the range, and only the first names are
  /// kept.
  public init(_ answer: [SeenFood]) {
    var foods: [Food] = []
    var places: [String: Int] = [:]
    for seen in answer.prefix(Rules.mostAnswerEntries) {
      let (name, isLost) = Self.bounded(seen.name)
      guard !name.isEmpty else { continue }
      let count = Rules.seenCounts.holding(seen.count)
      // A cut name may have been any food, so nothing is added to it or from it.
      let key = isLost ? nil : name.lowercased()
      if let key, let place = places[key] {
        foods[place].count = max(foods[place].count, count)
      } else if foods.count < Rules.mostFoodsSeen {
        if let key { places[key] = foods.count }
        foods.append(Food(name: name, isCut: isLost, count: count, ungathered: seen.ungathered))
      }
    }
    self.foods = foods
  }

  /// A name of any length as plain text of no more than the longest, and whether words were lost.
  static func bounded(_ text: String) -> (name: String, isLost: Bool) {
    let scalars = text.unicodeScalars
    let start = scalars.prefix(Rules.mostAnswerNameScalars)
    let (name, isCut) = Meal.cutName(
      from: String(String.UnicodeScalarView(start)), longest: Rules.longestSeenName)
    return (name, isCut || start.endIndex != scalars.endIndex)
  }
}
