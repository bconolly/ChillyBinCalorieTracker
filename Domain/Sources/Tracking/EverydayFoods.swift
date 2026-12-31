import Foundation

/// What one of a listed food is, by the label of one of the food's serves or by weight.
enum ListedServe: Equatable, Sendable {
  case labelled(String)
  case weighed(grams: Int)

  /// A serve's label, or a weight written as `= 250 g`.
  init(_ text: String) {
    let parts = text.split(separator: " ")
    if parts.count == 3, parts[0] == "=", parts[2] == "g", let grams = Int(parts[1]) {
      self = .weighed(grams: grams)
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
  /// Nil where the line names none, for the food's usual serve.
  let serve: ListedServe?
}

/// The names checked by hand. A match is corrected in `Resources/everyday-foods.txt`.
enum EverydayFoods {
  /// A line for each name: `name | id | the food's name | one serve of it`. A line starting with `#` is a heading.
  static let text =
    Bundle.module.url(forResource: "everyday-foods", withExtension: "txt")
    .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

  static let bundled: [EverydayFood] = text.split(separator: "\n").compactMap { line in
    let fields = line.split(separator: " | ").map(String.init)
    guard !line.hasPrefix("#"), (3...4).contains(fields.count) else { return nil }
    let serve = fields.count == 4 ? ListedServe(fields[3]) : nil
    return EverydayFood(name: fields[0], id: fields[1], foodName: fields[2], serve: serve)
  }

  private static let keyed = bundled.map { (words: FoodSearch.words($0.name), food: $0) }

  /// The listed name that is these words in this order, each in the singular or the plural.
  static func named(_ words: [FoodSearch.Word]) -> EverydayFood? {
    let said = words.map(FoodSearch.Wanted.whole)
    return keyed.first { listed in
      listed.words.count == said.count && zip(said, listed.words).allSatisfy { $0.isWhole($1) }
    }?.food
  }
}
