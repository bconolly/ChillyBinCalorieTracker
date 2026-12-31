import FamilySharing
import Foundation

extension Portion {
  /// The portion offered for a food seen as weighing `grams`: whole usual serves where they come
  /// close to it, and otherwise a weight.
  static func first(of food: Food, grams: Int) -> Portion {
    // Held to what can be seen, which is never more energy than a meal can have.
    let grams = min(max(grams, 1), Rules.seenGrams.upperBound)
    // A food with no usual serve is offered by weight, rather than as so many times 100 g.
    if food.hasEverydayServe {
      let serve = food.usualServe
      let count = max(1, (grams * 10 + serve.tenthsOfAGram / 2) / serve.tenthsOfAGram)
      if (serve.tenthsOfAGram * count).isWithin(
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
}
