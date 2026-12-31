import FamilySharing
import Foundation

extension Portion {
  /// The portion offered for a food seen as weighing `grams`: whole usual serves where they come
  /// close to it, and otherwise a weight.
  static func first(of food: Food, grams: Int) -> Portion {
    // Held to what can be seen, which is never more energy than a meal can have.
    let grams = Rules.seenGrams.holding(grams)
    // A food with no usual serve is offered by weight, rather than as so many times 100 g.
    if food.hasEverydayServe {
      let serve = food.usualServe
      let count = max(1, (grams * 10 + serve.tenthsOfAGram / 2) / serve.tenthsOfAGram)
      if count <= Rules.mostFirstServes,
        (serve.tenthsOfAGram * count).isWithin(
          percent: Rules.firstServeAgreementPercent, of: grams * 10),
        let portion = try? Portion(of: food, .serves(serve, count: count))
      {
        return portion
      }
    }
    let step = Rules.photoGramStep
    // No food of the table has more than `Rules.mostEnergyPer100g`, so this is always a portion.
    return try! Portion(of: food, .grams(max(step, (grams + step / 2) / step * step)))
  }

  /// One serve, or one step of weight, up or down. Nil past a limit.
  fileprivate func stepped(up: Bool) -> Portion? {
    let sign = up ? 1 : -1
    switch amount {
    case .serves(let serve, let count):
      return try? Portion(of: food, .serves(serve, count: count + sign))
    case .grams(let grams):
      return try? Portion(of: food, .grams(grams + sign * Rules.photoGramStep))
    }
  }
}

/// The meal got from a photo, as it is checked before being added to a meal. Its states and moves
/// are those of `DraftProgress`.
public struct PhotoMeal: Sendable {
  public typealias Attempt = DraftAttempt
  public typealias State = DraftState<[Row], Reason>

  /// One food of the photo, or one the person added.
  public struct Row: Identifiable, Equatable, Sendable {
    public let id = UUID()
    /// Nil for a food that is not in the food list.
    public fileprivate(set) var portion: Portion?
    fileprivate let seenName: String
    /// What a food chosen for the row starts from.
    fileprivate let grams: Int

    public var name: String { portion?.food.name ?? seenName }
    public var energy: Energy? { portion?.energy }
    public var canLower: Bool { portion?.stepped(up: false) != nil }
    public var canRaise: Bool { portion?.stepped(up: true) != nil }
  }

  /// Why there is nothing to propose.
  public enum Reason: Equatable, Sendable {
    case noFoodFound, unreadablePicture, tookTooLong, notAvailable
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
      Row(
        portion: matched.food.map { Portion.first(of: $0, grams: matched.seen.grams) },
        seenName: matched.seen.name, grams: matched.seen.grams)
    }
    progress.answer(rows.isEmpty ? .unavailable(.noFoodFound) : .proposed(rows), for: attempt)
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

  /// In the order seen, with any added after.
  public var rows: [Row] {
    if case .proposed(let rows) = state { rows } else { [] }
  }

  /// The energy of the foods that are in the list.
  public var total: Energy {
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
    change(row) { $0.portion = portion }
  }

  /// A food for the row, in a portion worked out from the grams seen.
  public mutating func choose(_ food: Food, for row: Row.ID) {
    change(row) { $0.portion = .first(of: food, grams: $0.grams) }
  }

  public mutating func remove(_ row: Row.ID) {
    progress.change { $0.removeAll { $0.id == row } }
  }

  public mutating func add(_ portion: Portion) {
    let row = Row(
      portion: portion, seenName: portion.food.name,
      grams: max(1, (portion.tenthsOfAGram + 5) / 10))
    progress.change { $0.append(row) }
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
