import Foundation

/// One way of measuring out a food, such as a slice.
public struct FoodServe: Hashable, Sendable {
  public let label: String
  /// A whole number, so that a serve's energy can be worked out with one rounding.
  public let tenthsOfAGram: Int

  /// For example "27 g" or "106.4 g".
  public var weightText: String {
    let (grams, tenths) = tenthsOfAGram.quotientAndRemainder(dividingBy: 10)
    return tenths == 0 ? "\(grams) g" : "\(grams).\(tenths) g"
  }

  /// The label with its weight, as some foods have two serves with one label. A label that is
  /// the weight is not said twice.
  public var text: String {
    label == weightText ? label : "\(label), \(weightText)"
  }
}

public struct Food: Identifiable, Hashable, Sendable {
  /// The source's public food key, which stays the same when the table is rebuilt.
  public let id: String
  public let name: String
  public let energyPer100g: Energy
  /// Never empty, with the usual serve first.
  public let serves: [FoodServe]

  public var usualServe: FoodServe { serves[0] }

  /// The label `scripts/build-food-table.py` gives a food it has no serve for.
  static let fallbackServeLabel = "100 g"

  public var hasEverydayServe: Bool { usualServe.label != Self.fallbackServeLabel }
}

/// The foods that come with the app. Every row of a table that exists has passed the checks.
public struct FoodTable: Sendable {
  public enum Fault: Sendable {
    case id, duplicateID, name, duplicateName, energy, noServes, serve
  }

  public enum Failure: Error, Equatable {
    case missing, damaged
    case refused(id: String, Fault)
  }

  /// Shown wherever the app credits its food data, as the licence requires.
  public static let credit =
    "Food data adapted from AUSNUT 2023, © Food Standards Australia New Zealand, CC BY 4.0. "
    + "FSANZ does not endorse this app."
  public static let licence = URL(string: "https://creativecommons.org/licenses/by/4.0/")!
  public static let source = URL(
    string:
      "https://www.foodstandards.gov.au/science-data/food-nutrient-databases/ausnut/data-files")!

  public let foods: [Food]

  /// The table built by `scripts/build-food-table.py`.
  public static func bundled() throws(Failure) -> FoodTable {
    try FoodTable(contentsOf: Bundle.module.url(forResource: "foods", withExtension: "json"))
  }

  init(contentsOf url: URL?) throws(Failure) {
    guard let url, let data = try? Data(contentsOf: url) else { throw .missing }
    try self.init(data: data)
  }

  /// Groups of rows, each `[id, name, kJ per 100 g, [[serve label, tenths of a gram]]]`.
  init(data: Data) throws(Failure) {
    guard let groups = try? JSONDecoder().decode([[Row]].self, from: data) else { throw .damaged }
    var foods: [Food] = []
    var ids: Set<String> = []
    var names: Set<String> = []
    for row in groups.joined() {
      let food = try Self.checked(row)
      guard ids.insert(food.id).inserted else { throw .refused(id: food.id, .duplicateID) }
      guard names.insert(food.name.lowercased()).inserted else {
        throw .refused(id: food.id, .duplicateName)
      }
      foods.append(food)
    }
    guard !foods.isEmpty else { throw .damaged }
    self.foods = foods
  }

  private static func checked(_ row: Row) throws(Failure) -> Food {
    // The source's public food key.
    guard row.id.wholeMatch(of: /F[0-9]+/) != nil else { throw .refused(id: row.id, .id) }
    guard isGoodText(row.name) else { throw .refused(id: row.id, .name) }
    guard let energy = Energy(kilojoules: row.kilojoules), energy <= Rules.mostEnergyPer100g else {
      throw .refused(id: row.id, .energy)
    }
    guard !row.serves.isEmpty else { throw .refused(id: row.id, .noServes) }
    let weights = 1...Rules.heaviestServeTenths
    guard row.serves.allSatisfy({ isGoodText($0.label) && weights.contains($0.tenthsOfAGram) })
    else { throw .refused(id: row.id, .serve) }
    return Food(id: row.id, name: row.name, energyPer100g: energy, serves: row.serves)
  }

  /// Held to the rules for a meal's name, and already as a meal would keep it.
  private static func isGoodText(_ text: String) -> Bool {
    (try? Meal.checked(text)) == text
  }

  private struct Row: Decodable {
    let id: String
    let name: String
    let kilojoules: Int
    let serves: [FoodServe]

    init(from decoder: any Decoder) throws {
      var row = try decoder.unkeyedContainer()
      id = try row.decode(String.self)
      name = try row.decode(String.self)
      kilojoules = try row.decode(Int.self)
      var list = try row.nestedUnkeyedContainer()
      var serves: [FoodServe] = []
      while !list.isAtEnd {
        var pair = try list.nestedUnkeyedContainer()
        serves.append(
          FoodServe(
            label: try pair.decode(String.self), tenthsOfAGram: try pair.decode(Int.self)))
        try FoodTable.requireEnd(of: pair)
      }
      self.serves = serves
      try FoodTable.requireEnd(of: row)
    }
  }

  private static func requireEnd(of container: any UnkeyedDecodingContainer) throws {
    guard container.isAtEnd else { throw Failure.damaged }
  }
}
