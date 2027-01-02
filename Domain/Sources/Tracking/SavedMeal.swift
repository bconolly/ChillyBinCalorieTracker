import Foundation

/// A meal's foods kept under a name, to be logged again. It is a copy, with no link to the meals
/// logged from it.
public struct SavedMeal: Identifiable, Hashable, Sendable {
  /// Why one cannot be kept.
  public enum Refusal: Error, Equatable {
    /// As for a food's name.
    case name(Meal.Refusal)
    /// As for a meal of the foods.
    case foods(Meal.FoodsRefusal)
    /// As many are kept as can be. `fullWords` says so.
    case full

    public static let fullWords =
      "You can keep \(Rules.mostSavedMeals) saved meals. Remove one to save another."
  }

  public let id: UUID
  public private(set) var name: String
  /// In the order eaten. Never empty.
  public let foods: [MealFood]
  /// When it was kept, or last logged since.
  public fileprivate(set) var lastUsed: Date

  /// The foods' names, as a meal of them is named.
  public var foodNames: String {
    foods.listedNames
  }

  /// The foods as they are said under the name. Nil where the name already says them.
  public var foodsNote: String? {
    name.lowercased() == foodNames.lowercased() ? nil : foodNames
  }

  /// Always the sum of the foods.
  public var energy: Energy {
    foods.energy
  }

  /// One to be kept, held to what may be entered now.
  public init(id: UUID = UUID(), name: String, foods: [MealFood], lastUsed: Date)
    throws(Refusal)
  {
    guard !foods.isEmpty else { throw .foods(.noFoods) }
    do {
      try Meal.checkLimits(count: foods.count, energy: foods.energy)
    } catch {
      throw .foods(error)
    }
    guard Meal.isATime(lastUsed) else { throw .foods(.noTime) }
    self.init(unchecked: id, name: try Self.checked(name), foods: foods, lastUsed: lastUsed)
  }

  private init(unchecked id: UUID, name: String, foods: [MealFood], lastUsed: Date) {
    self.id = id
    self.name = name
    self.foods = foods
    self.lastUsed = lastUsed
  }

  /// For one read back from a store, held to outer limits only, like `Meal.saved`. Nil for one
  /// that is damaged.
  public static func saved(id: UUID, name: String, foods: [MealFood], lastUsed: Date)
    -> SavedMeal?
  {
    guard Meal.isSoundName(name), Meal.isSound(foods, at: lastUsed) else { return nil }
    return SavedMeal(unchecked: id, name: name, foods: foods, lastUsed: lastUsed)
  }

  /// The same under another name. Nothing else is checked again.
  public func renamed(to name: String) throws(Refusal) -> SavedMeal {
    var renamed = self
    renamed.name = try Self.checked(name)
    return renamed
  }

  /// The same, last used at `instant`. For a store.
  public func used(at instant: Date) -> SavedMeal {
    var used = self
    used.lastUsed = instant
    return used
  }

  private static func checked(_ name: String) throws(Refusal) -> String {
    do {
      return try Meal.checked(name, longest: Rules.longestSavedMealName)
    } catch {
      throw .name(error)
    }
  }

  /// A name to start from, such as "Toast and banana": what each food's name says before its first
  /// comma, once each, cut to the longest.
  public static func suggestedName(for foods: [MealFood]) -> String {
    var parts: [String] = []
    for food in foods {
      let start = food.name.split(separator: ",", omittingEmptySubsequences: false).first ?? ""
      let said = start.trimmingCharacters(in: .whitespacesAndNewlines)
      let part = said.isEmpty ? food.name : said
      let next = parts.isEmpty ? part : inSentence(part)
      if !parts.contains(where: { $0.lowercased() == next.lowercased() }) { parts.append(next) }
    }
    let last = parts.count > 1 ? " and \(parts.removeLast())" : ""
    let name = Meal.name(
      from: parts.joined(separator: ", ") + last, longest: Rules.longestSavedMealName)
    return name.isEmpty ? "Saved meal" : name
  }

  /// With no capital, unless the word is one of capitals, such as "BBQ".
  private static func inSentence(_ text: String) -> String {
    guard text.dropFirst().first?.isUppercase != true else { return text }
    return text.prefix(1).lowercased() + text.dropFirst()
  }
}

/// What came of keeping a meal.
public enum KeptMeal: Equatable, Sendable {
  case added(SavedMeal)
  /// Its foods were kept before, so the screen shows it as kept and no second is made.
  case alreadyKept(SavedMeal)

  public var saved: SavedMeal {
    switch self {
    case .added(let saved), .alreadyKept(let saved): saved
    }
  }
}

/// The saved meals as they are shown.
public struct SavedMealList: Hashable, Sendable {
  /// The latest used first.
  public let all: [SavedMeal]
  /// How many cannot be read. They are left where they are.
  public let unreadable: Int
  /// Whether none can be read at all, and so none can be kept or changed.
  public let isUnreadable: Bool

  /// Those offered when a meal is to be logged.
  public var onPanel: [SavedMeal] {
    Array(all.prefix(Rules.savedMealsOnPanel))
  }

  /// How many there are to "See all" of. Nil when `onPanel` has them all.
  public var seeAll: Int? {
    all.count > Rules.savedMealsOnPanel ? all.count : nil
  }

  /// What could not be read, to be said on the screen.
  public var note: String? {
    if isUnreadable { return TrackerData.unreadableNote("My meals") }
    guard unreadable > 0 else { return nil }
    return TrackerData.unreadableNote("\(unreadable) of my meals")
  }

  /// The one that keeps these foods, in this order and with these amounts and energies.
  public func keeping(_ foods: [MealFood]) -> SavedMeal? {
    all.first { $0.foods == foods }
  }
}

/// A saved meal as a store keeps it, in plain values that are checked on the way back. All are
/// optional, so that a store can give back whatever it holds.
public struct SavedMealRecord: Hashable, Sendable {
  public let name: String?
  /// As `MealRecord.foods`.
  public let foods: Data?
  public let lastUsed: Date?

  public init(name: String?, foods: Data?, lastUsed: Date?) {
    self.name = name
    self.foods = foods
    self.lastUsed = lastUsed
  }

  public init(_ saved: SavedMeal) {
    self.init(
      name: saved.name, foods: MealRecord.encoded(saved.foods), lastUsed: saved.lastUsed)
  }

  /// Nil when the record is damaged.
  public func savedMeal(id: UUID) -> SavedMeal? {
    guard let name, let foods, let lastUsed, let read = MealRecord.decoded(foods) else {
      return nil
    }
    return SavedMeal.saved(id: id, name: name, foods: read, lastUsed: lastUsed)
  }
}
