import Foundation

/// The units a serve can be said by without the rest of its label, with more than one of each.
/// A label of any other shape is said in full, as cutting it could change what it means.
private let units: [String: (one: String, many: String)] = {
  var units = [
    "tablespoon": (one: "tbsp", many: "tbsp"), "teaspoon": (one: "tsp", many: "tsp"),
    "sandwich": ("sandwich", "sandwiches"), "potato": ("potato", "potatoes"),
    "tomato": ("tomato", "tomatoes"), "mango": ("mango", "mangoes"),
    "peach": ("peach", "peaches"), "nectarine": ("nectarine", "nectarines"),
    "cherry": ("cherry", "cherries"), "berry": ("berry", "berries"),
    "danish": ("danish", "danishes"),
  ]
  let regular = [
    "apple", "apricot", "bagel", "banana", "bar", "biscuit", "bowl", "breast", "burger", "can",
    "carton", "chop", "clove", "cob", "container", "croissant", "crumpet", "cube", "cup",
    "doughnut", "drumstick", "dumpling", "egg", "fillet", "fish finger", "handful",
    "hash brown", "kiwifruit", "mandarin", "meatball", "muffin", "nugget", "olive", "packet",
    "pancake", "pear", "piece", "pie", "plum", "rasher", "sausage", "scone", "scoop", "slice",
    "spear", "spring roll", "steak", "taco", "takeaway serve", "thigh", "tortilla", "waffle",
    "wing",
  ]
  for unit in regular { units[unit] = (unit, unit + "s") }
  return units
}()

extension FoodServe {
  /// `count` of this serve in few words, such as "2 slices", or the label itself.
  public func shortText(count: Int) -> String {
    if label.hasPrefix("1 ") {
      // What follows the unit is its size, which the energy beside it already tells apart.
      let named = label.dropFirst(2).prefix { $0 != "," && $0 != "(" }
      let name = named.trimmingCharacters(in: .whitespaces)
      if let unit = units[name] { return "\(count) \(count == 1 ? unit.one : unit.many)" }
    }
    return label.times(tenths: count * 10)
  }
}

extension Portion {
  /// The amount as a row of a result shows it. `amountText` is what is kept.
  public var shortAmountText: String {
    switch amount {
    case .serves(let serve, let count): serve.shortText(count: count)
    case .grams: amountText
    }
  }
}
