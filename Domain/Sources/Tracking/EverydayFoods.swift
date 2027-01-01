import Foundation

/// What one of a listed food is, by the label of one of the food's serves or by weight.
enum ListedServe: Equatable, Sendable {
  case labelled(String)
  case weighed(grams: Int)
  /// A weight that no portion can have.
  case usual

  /// A serve's label, or a weight written as `= 250 g`.
  init(_ text: String) {
    let parts = text.split(separator: " ")
    if parts.count == 3, parts[0] == "=", parts[2] == "g", let grams = Int(parts[1]) {
      self = Rules.grams.contains(grams) ? .weighed(grams: grams) : .usual
    } else {
      self = .labelled(text)
    }
  }
}

/// A name a photo model is likely to say, with the food of the table that is its ordinary form.
struct EverydayFood: Equatable, Sendable {
  let name: String
  let id: String
  /// The table's own name for it, kept beside the id so that the list can be read and checked.
  let foodName: String
  let serve: ListedServe
  /// Whether one serve is one thing that is counted, rather than a plate, a bowl or a handful.
  let isOnePiece: Bool

  /// The serve of `food`, the food of the table that the line names.
  func firstServe(of food: Food) -> FirstServe {
    let size: FirstServe.Size =
      switch serve {
      case .weighed(let grams): .grams(grams)
      case .labelled(let label):
        .serve(food.serves.first { $0.label == label } ?? food.usualServe)
      case .usual: .serve(food.usualServe)
      }
    return FirstServe(size, isOnePiece: isOnePiece)
  }
}

/// The text of a list that comes with the app, empty where it cannot be read.
func bundledList(_ resource: String) -> String {
  Bundle.module.url(forResource: resource, withExtension: "txt")
    .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
}

/// The ` | ` fields of each line of such a list. A line starting with `#` is a heading.
func listRows(_ text: String) -> [[String]] {
  text.split(separator: "\n").filter { !$0.hasPrefix("#") }
    .map { $0.split(separator: " | ").map(String.init) }
}

/// The names in one field of such a line.
func listNames(_ field: String) -> [String] {
  field.split(separator: ", ").map(String.init)
}

/// The names checked by hand. A match is corrected in `Resources/everyday-foods.txt`.
enum EverydayFoods {
  /// A line for each name: `name | id | the food's name | one serve of it | one or many`, the last
  /// saying whether the serve is one piece or holds many.
  static let text = bundledList("everyday-foods")

  static let bundled: [EverydayFood] = listRows(text).compactMap { fields in
    guard fields.count == 5, ["one", "many"].contains(fields[4]) else {
      return nil
    }
    return EverydayFood(
      name: fields[0], id: fields[1], foodName: fields[2], serve: ListedServe(fields[3]),
      isOnePiece: fields[4] == "one")
  }

  /// The serve of the first line that names this food, or else its usual one.
  static func firstServe(of food: Food) -> FirstServe {
    bundled.first { $0.id == food.id && $0.foodName == food.name }?.firstServe(of: food)
      ?? FirstServe(.serve(food.usualServe), isOnePiece: false)
  }

  private static let keyed = bundled.map { (words: FoodSearch.words($0.name), food: $0) }

  /// The listed name that is these words in this order, each in the singular or the plural.
  static func named(_ words: [FoodSearch.Word]) -> EverydayFood? {
    let said = words.map(FoodSearch.Wanted.whole)
    return keyed.first { FoodSearch.isSame(said, $0.words) }?.food
  }
}
