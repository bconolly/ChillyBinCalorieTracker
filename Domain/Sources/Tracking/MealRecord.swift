import Foundation

/// What a meal says beyond its id and time, as a store keeps it, in plain values that are checked
/// on the way back. All are optional, so that a store can give back whatever it holds.
public struct MealRecord: Hashable, Sendable {
  /// The foods' names in one line.
  public let name: String?
  /// The total.
  public let kilojoules: Int?
  public let type: String?
  /// Nil for a meal saved before meals had foods.
  public let foods: Data?

  /// Kept as one value so that a meal is never read with a food or their order lost.
  private struct Food: Codable {
    let name: String
    let amount: String
    let kilojoules: Int
  }

  /// Only stops damaged data from being decoded. Several times what can be entered.
  static let mostFoodsBytes = 1_000_000
  private static let checksumBytes = 8

  public init(name: String?, kilojoules: Int?, type: String?, foods: Data?) {
    self.name = name
    self.kilojoules = kilojoules
    self.type = type
    self.foods = foods
  }

  public init(_ meal: Meal) {
    let foods = meal.foods.map {
      Food(name: $0.name, amount: $0.amount, kilojoules: $0.energy.kilojoules)
    }
    // Text and whole numbers always encode. Were that to fail, empty bytes read as damaged,
    // where no bytes would read as a meal of one food.
    let bytes = (try? JSONEncoder().encode(foods)).map(Self.sealed) ?? Data()
    self.init(
      name: meal.name, kilojoules: meal.energy.kilojoules, type: meal.type.rawValue, foods: bytes)
  }

  /// Nil when the record is damaged. A type that is missing or not known does not lose the meal:
  /// it is that of the time of day the meal was logged, in `timeZone`.
  public func meal(id: UUID, day: LocalDay, loggedAt: Date, timeZone: TimeZone) -> Meal? {
    guard let name, let kilojoules, let energy = Energy(kilojoules: kilojoules) else { return nil }
    let known = type.flatMap(MealType.init(rawValue:))
    guard let foods else {
      return Meal.savedWithoutType(
        id: id, name: name, energy: energy, day: day, loggedAt: loggedAt, type: known,
        timeZone: timeZone)
    }
    // The joined name has no limit of its own here, as many long names make a long one.
    guard !name.allSatisfy(\.isWhitespace), let read = Self.decoded(foods), read.energy == energy
    else { return nil }
    return Meal.saved(
      id: id, type: known ?? .usual(at: loggedAt, in: timeZone), foods: read, day: day,
      loggedAt: loggedAt)
  }

  /// `payload` behind a checksum, as a changed letter would otherwise read as another food.
  static func sealed(_ payload: Data) -> Data {
    checksum(payload) + payload
  }

  /// FNV-1a, which changes whenever any one byte does. It guards against damage, not tampering.
  private static func checksum(_ payload: Data) -> Data {
    let sum = payload.reduce(0xcbf2_9ce4_8422_2325 as UInt64) {
      ($0 ^ UInt64($1)) &* 0x100_0000_01b3
    }
    return withUnsafeBytes(of: sum.bigEndian) { Data($0) }
  }

  private static func decoded(_ bytes: Data) -> [MealFood]? {
    guard bytes.count <= mostFoodsBytes else { return nil }
    let payload = Data(bytes.dropFirst(checksumBytes))
    guard bytes.prefix(checksumBytes) == checksum(payload),
      let kept = try? JSONDecoder().decode([Food].self, from: payload),
      kept.count <= Meal.mostSavedFoods
    else { return nil }
    let foods = kept.compactMap { food in
      Energy(kilojoules: food.kilojoules).flatMap {
        MealFood.saved(name: food.name, amount: food.amount, energy: $0)
      }
    }
    return foods.count == kept.count ? foods : nil
  }
}
