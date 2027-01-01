import FamilySharing
import Foundation

/// What one of a seen food is taken to be.
public struct FirstServe: Equatable, Sendable {
  /// One of the food's own serves, or a weight where it has none that fits.
  public enum Size: Equatable, Sendable {
    case serve(FoodServe)
    case grams(Int)
  }

  public let size: Size
  /// Whether it is one thing that is counted, such as an egg, rather than a plate, a bowl or a
  /// handful.
  public let isOnePiece: Bool

  public init(_ size: Size, isOnePiece: Bool) {
    self.size = size
    self.isOnePiece = isOnePiece
  }
}

extension Portion {
  /// The portion offered for a food seen `count` times over: so many serves, and otherwise their
  /// weight. It is held to what a meal can have. With no serve named, the food's usual one is
  /// taken, as not one piece.
  static func first(of food: Food, count: Int, serve: FirstServe? = nil) -> Portion {
    let serve = serve ?? FirstServe(.serve(food.usualServe), isOnePiece: false)
    var count = Rules.seenCounts.holding(count)
    if !serve.isOnePiece && count > Rules.mostServesOfMany { count = 1 }
    let tenths: Int
    switch serve.size {
    case .grams(let grams):
      tenths = grams * 10 * count
    case .serve(let serve):
      // A food with no usual serve is offered by weight, rather than as so many times 100 g.
      if serve.label != Food.fallbackServeLabel, count <= Rules.mostFirstServes,
        let portion = try? Portion(of: food, .serves(serve, count: count))
      {
        return portion
      }
      tenths = serve.tenthsOfAGram * count
    }
    let per100 = food.energyPer100g.kilojoules
    let most = per100 > 0 ? Energy.mostPerMeal.kilojoules * 100 / per100 : Rules.grams.upperBound
    let grams = Rules.grams.holding(min((tenths + 5) / 10, most))
    // Held to the weights and to the energy of a meal, so this is always a portion.
    return try! Portion(of: food, .grams(grams))
  }

  /// One serve, or one step of weight, up or down. Nil past a limit.
  fileprivate func stepped(up: Bool) -> Portion? {
    switch amount {
    case .serves(let serve, let count):
      return try? Portion(of: food, .serves(serve, count: count + (up ? 1 : -1)))
    case .grams(let grams):
      // A step down from the weight that large steps start at is a small one.
      let isLarge = up ? grams >= Rules.photoLargeGramsFrom : grams > Rules.photoLargeGramsFrom
      let step = isLarge ? Rules.photoLargeGramStep : Rules.photoGramStep
      let next = up ? (grams / step + 1) * step : (grams - 1) / step * step
      guard next >= Rules.photoGramStep else { return nil }
      return try? Portion(of: food, .grams(next))
    }
  }
}

/// The meal got from a photo, as it is checked before being added to a meal. Its states and moves
/// are those of `DraftProgress`.
public struct PhotoMeal: PictureDraft, Sendable {
  public typealias Attempt = DraftAttempt
  public typealias State = DraftState<[Row], Reason>

  /// A food that one of a photo's may be.
  public struct Choice: Identifiable, Equatable, Sendable {
    public let name: String
    public let food: Food
    let serve: FirstServe

    init(name: String, food: Food, serve: FirstServe) {
      self.name = PhotoMeal.capitalised(name)
      self.food = food
      self.serve = serve
    }

    public var id: Food.ID { food.id }
  }

  /// One food of the photo.
  public struct Row: Identifiable, Equatable, Sendable {
    public let id = UUID()
    /// Nil for a food that is not in the food list.
    public fileprivate(set) var portion: Portion?
    /// The name the photo gave the food, which it keeps whatever is chosen for it.
    public let seenName: String
    /// What a food chosen for the row starts from.
    fileprivate let count: Int
    /// What the food may be, the row's own among them, or none.
    fileprivate var choices: [Choice]

    /// The choices that the food is not now.
    public var otherChoices: [Choice] { choices.filter { $0.id != portion?.food.id } }

    public var name: String { portion?.food.name ?? seenName }
    public var energy: Energy? { portion?.energy }
    public var canLower: Bool { portion?.stepped(up: false) != nil }
    public var canRaise: Bool { portion?.stepped(up: true) != nil }

    /// A portion chosen by hand. The choices go for good once it is of none of them.
    fileprivate mutating func put(_ portion: Portion) {
      self.portion = portion
      if !choices.contains(where: { $0.id == portion.food.id }) { choices = [] }
    }
  }

  /// Why there is nothing to propose.
  public enum Reason: Equatable, Sendable {
    case noFoodFound, unreadablePicture, tookTooLong, notAvailable
    /// Every food that was proposed has been taken out.
    case allRemoved
  }

  /// Why the meal cannot be saved yet.
  public enum Problem: Error, Equatable {
    /// The first such food, by the name it was seen as.
    case notInFoodList(String)
    case food(MealFood.Refusal)
    case meal(Meal.FoodsRefusal)
  }

  /// Why there are no foods to give.
  public enum Refusal: Error, Equatable {
    case notProposed
    case problem(Problem)
  }

  private var progress = DraftProgress<[Row], Reason>()

  public var state: State { progress.state }
  public var attempt: Attempt { progress.attempt }

  public init() {}

  /// The foods seen, matched to the table, as `FoodLibrary.matched` gives them.
  public mutating func found(_ foods: [MatchedFood], for attempt: Attempt) {
    let rows = foods.map { matched in
      let first = matched.choices.first
      return Row(
        portion: (first?.food ?? matched.food).map {
          Portion.first(of: $0, count: matched.seen.count, serve: first?.serve ?? matched.serve)
        },
        // Only as it is shown: the food was matched before this.
        seenName: Self.capitalised(matched.seen.name),
        count: matched.seen.count, choices: matched.choices)
    }
    progress.answer(rows.isEmpty ? .unavailable(.noFoodFound) : .proposed(rows), for: attempt)
  }

  private static func capitalised(_ name: String) -> String {
    name.prefix(1).uppercased() + name.dropFirst()
  }

  /// The read ended with an error, as a `FoodRecogniser` throws.
  public mutating func failed(_ error: any Error, for attempt: Attempt) {
    let reason: Reason =
      switch error {
      case is TimedOut: .tookTooLong
      case is RecogniserUnavailable: .notAvailable
      default: .unreadablePicture
      }
    progress.failed(error, for: attempt, because: reason)
  }

  public mutating func retake() {
    progress.retake()
  }

  /// Cancelled, or left to type the food instead.
  public mutating func discard() {
    progress.discard()
  }

  /// In the order seen.
  public var rows: [Row] {
    if case .proposed(let rows) = state { rows } else { [] }
  }

  /// The energy of the foods that are in the list.
  public var total: Energy { Self.total(of: rows) }

  static func total(of rows: [Row]) -> Energy {
    rows.compactMap(\.energy).reduce(.zero, +)
  }

  public mutating func raise(_ row: Row.ID) {
    change(row) { $0.portion = $0.portion?.stepped(up: true) ?? $0.portion }
  }

  public mutating func lower(_ row: Row.ID) {
    change(row) { $0.portion = $0.portion?.stepped(up: false) ?? $0.portion }
  }

  /// A portion chosen on the food's own screen, of the row's food or another.
  public mutating func set(_ portion: Portion, for row: Row.ID) {
    change(row) { $0.put(portion) }
  }

  /// A food for the row, in the serve the list names for it, or else its usual one, as many times
  /// as were seen.
  public mutating func choose(_ food: Food, for row: Row.ID) {
    let serve = EverydayFoods.firstServe(of: food)
    change(row) { $0.put(.first(of: food, count: $0.count, serve: serve)) }
  }

  /// One of the row's choices, in its own serve, as many times as were seen.
  public mutating func take(_ choice: Choice, for row: Row.ID) {
    change(row) { $0.put(.first(of: choice.food, count: $0.count, serve: choice.serve)) }
  }

  public mutating func remove(_ row: Row.ID) {
    progress.change { $0.removeAll { $0.id == row } }
    if state == .proposed([]) { progress.withdraw(because: .allRemoved) }
  }

  /// Nil while nothing is proposed.
  public var problem: Problem? {
    guard case .proposed(let rows) = state else { return nil }
    do {
      _ = try Self.foods(of: rows)
      return nil
    } catch {
      return error
    }
  }

  /// The foods as they would be added to the meal. There are none while there is a problem, so
  /// that a food not in the list is never saved.
  public func foods() throws(Refusal) -> [MealFood] {
    guard case .proposed(let rows) = state else { throw .notProposed }
    do {
      return try Self.foods(of: rows)
    } catch {
      throw .problem(error)
    }
  }

  /// To be called once the foods are saved or listed. Does nothing while there are none to give.
  public mutating func finish() {
    guard (try? foods()) != nil else { return }
    progress.give()
  }

  /// Whether an answer for `attempt` is still wanted.
  func isAwaiting(_ attempt: Attempt) -> Bool {
    progress.isAwaiting(attempt)
  }

  private static func foods(of rows: [Row]) throws(Problem) -> [MealFood] {
    var foods: [MealFood] = []
    for row in rows {
      guard let portion = row.portion else { throw .notInFoodList(row.seenName) }
      do {
        foods.append(try portion.mealFood())
      } catch {
        throw .food(error)
      }
    }
    guard !foods.isEmpty else { throw .meal(.noFoods) }
    do {
      try Meal.checkLimits(count: foods.count, energy: foods.energy)
    } catch {
      throw .meal(error)
    }
    return foods
  }

  private mutating func change(_ row: Row.ID, _ edit: (inout Row) -> Void) {
    progress.change { rows in
      guard let index = rows.firstIndex(where: { $0.id == row }) else { return }
      edit(&rows[index])
    }
  }
}
