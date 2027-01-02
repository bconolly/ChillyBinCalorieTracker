import Foundation

/// A meal being put together: a new one, or a saved one being changed. Nothing is stored until
/// what `meal` gives is saved.
///
/// The type of a new meal is filled in when it is started and then only the person changes it,
/// even if the hour or the day has moved on by the time it is saved, so that what is on screen
/// never changes on its own. Its time is that of saving, and so is its day, unless it is a meal
/// missed on an earlier day, which keeps the day it was started for.
public struct MealBuilder: Sendable {
  /// A food in the list, with an id of its own so that two alike stay apart.
  public struct Item: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public fileprivate(set) var food: MealFood
  }

  /// The meal's id, fixed at the start so that saving twice saves one meal.
  public let id: UUID
  public var type: MealType
  /// In the order they were added.
  public private(set) var items: [Item]
  /// The saved meal being changed. Nil for a new one.
  private let original: Meal?
  /// The day of a meal added to an earlier day. Nil for one eaten now, and for a saved one.
  public let missedOn: LocalDay?

  /// A new meal. `logged` is the types already logged today.
  public init(clock: some Clock, logged: Set<MealType>) {
    id = UUID()
    type = .usual(on: clock, logged: logged)
    items = []
    original = nil
    missedOn = nil
  }

  /// A meal missed on an earlier day. `logged` is the types already logged on that day.
  public init(missedOn day: LocalDay, logged: Set<MealType>) {
    id = UUID()
    type = .missed(logged: logged)
    items = []
    original = nil
    missedOn = day
  }

  /// A saved meal, to change. It keeps its id, day and time logged.
  public init(changing meal: Meal) {
    id = meal.id
    type = meal.type
    items = meal.foods.map { Item(food: $0) }
    original = meal
    missedOn = nil
  }

  public var foods: [MealFood] { items.map(\.food) }
  public var energy: Energy { foods.energy }
  public var canSave: Bool { !items.isEmpty }

  /// Whether cancelling would lose something: foods listed for a new meal, or a change to a saved
  /// one.
  public var losesOnCancel: Bool {
    guard let original else { return !items.isEmpty }
    return foods != original.foods || type != original.type
  }

  public mutating func add(_ food: MealFood) throws(Meal.FoodsRefusal) {
    try add([food])
  }

  /// All of them, such as those of a meal logged again, or none.
  public mutating func add(_ new: [MealFood]) throws(Meal.FoodsRefusal) {
    try Meal.checkLimits(count: items.count + new.count, energy: energy + new.energy)
    items += new.map { Item(food: $0) }
  }

  /// Does nothing if the food is no longer listed. A change that makes the meal smaller is taken
  /// even if the meal is still over the limit, as one saved under looser limits can be.
  public mutating func change(_ item: Item.ID, to food: MealFood) throws(Meal.FoodsRefusal) {
    guard let index = items.firstIndex(where: { $0.id == item }) else { return }
    var changed = items
    changed[index].food = food
    let total = changed.map(\.food).energy
    guard total.fitsAMeal || total <= energy else { throw .tooMuchEnergy }
    items = changed
  }

  public mutating func remove(_ item: Item.ID) {
    items.removeAll { $0.id == item }
  }

  /// The meal to save. A saved one left as it was is given back as it is, even where it could no
  /// longer be entered.
  public func meal(clock: some Clock) throws(Meal.FoodsRefusal) -> Meal {
    guard let original else {
      guard let missedOn else { return try Meal(id: id, type: type, foods: foods, clock: clock) }
      return try Meal(id: id, type: type, foods: foods, day: missedOn, loggedAt: clock.now)
    }
    guard losesOnCancel else { return original }
    return try Meal(
      id: id, type: type, foods: foods, day: original.day, loggedAt: original.loggedAt)
  }
}
