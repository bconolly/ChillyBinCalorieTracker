import Foundation

/// A name a photo model is likely to say, with the food of the table that is its ordinary form.
struct EverydayFood: Equatable, Sendable {
  let name: String
  let id: String
  /// The table's own name for it, kept beside the id so that the list can be read and checked.
  let foodName: String
}

/// The names checked by hand. A match is corrected in `Resources/everyday-foods.txt`.
enum EverydayFoods {
  /// A line for each name: `name | id | the food's name`. A line starting with `#` is a heading.
  static let text =
    Bundle.module.url(forResource: "everyday-foods", withExtension: "txt")
    .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

  static let bundled: [EverydayFood] = text.split(separator: "\n").compactMap { line in
    let fields = line.split(separator: " | ").map(String.init)
    guard !line.hasPrefix("#"), fields.count == 3 else { return nil }
    return EverydayFood(name: fields[0], id: fields[1], foodName: fields[2])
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
