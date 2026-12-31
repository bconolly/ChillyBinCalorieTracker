import FamilySharing
import Foundation
import TestSupport
import Testing

@testable import Tracking

private let cup = FoodServe(label: "1 cup", tenthsOfAGram: 1900)

private func food(_ name: String, per100: Int = 660, serves: [FoodServe] = [cup]) -> Food {
  Food(id: name, name: name, energyPer100g: kilojoules(per100), serves: serves)
}

private let rice = food("Rice")
private let oil = food(
  "Oil", per100: 3700, serves: [FoodServe(label: "1 cup", tenthsOfAGram: 2300)])
private let loose = food("Loose", serves: [FoodServe(label: "100 g", tenthsOfAGram: 1000)])

private func matched(_ seen: [(String, Int, Food?)]) -> [MatchedFood] {
  let foods = SeenFoods(seen.map { SeenFood(name: $0.0, grams: $0.1) }).foods
  return zip(foods, seen).map { MatchedFood(seen: $0, food: $1.2) }
}

private func proposed(_ seen: [(String, Int, Food?)] = [("rice", 200, rice)]) -> PhotoMeal {
  var meal = PhotoMeal()
  meal.found(matched(seen), for: meal.attempt)
  return meal
}

private let dinner: [(String, Int, Food?)] = [("rice", 200, rice), ("satay sauce", 40, nil)]

private func amounts(_ meal: PhotoMeal) -> [String] {
  meal.rows.map { $0.portion?.amountText ?? "? \($0.name)" }
}

struct FirstPortionTests {
  @Test(arguments: [
    (190, "1 cup, 190 g"), (159, "1 cup, 190 g"), (237, "1 cup, 190 g"), (158, "160 g"),
    (238, "240 g"), (380, "2 × 1 cup, 190 g"), (95, "100 g"), (1, "10 g"), (4, "10 g"),
    (15, "20 g"), (1900, "10 × 1 cup, 190 g"), (2000, "2000 g"),
  ])
  func isWholeServesWithinAFifthOrElseAWeight(grams: Int, text: String) {
    #expect(Portion.first(of: rice, grams: grams).amountText == text)
  }

  @Test func isAWeightWhereTheFoodHasNoUsualServe() {
    #expect(Portion.first(of: loose, grams: 104).amountText == "100 g")
    #expect(Portion.first(of: loose, grams: 104).amount == .grams(100))
  }

  @Test func isAWeightWhereWholeServesWouldBeMoreThanAMeal() {
    #expect(Portion.first(of: oil, grams: 2000).amount == .serves(oil.usualServe, count: 9))
    // One drum is within a fifth of the weight, and alone is more than a meal can have.
    let drum = food(
      "Drum", per100: 3700, serves: [FoodServe(label: "1 drum", tenthsOfAGram: 23_500)])
    #expect(Portion.first(of: drum, grams: 2000).amount == .grams(2000))
  }
}

struct PhotoMealTests {
  @Test func showsTheFoodsSeenInOrder() {
    let meal = proposed(dinner)
    #expect(amounts(meal) == ["1 cup, 190 g", "? satay sauce"])
    #expect(meal.rows.map(\.name) == ["Rice", "satay sauce"])
    #expect(Set(meal.rows.map(\.id)).count == 2)
    #expect(meal.total == kilojoules(1254))
    #expect(meal.rows[1].energy == nil)
  }

  @Test func cannotBeSavedWithAFoodNotInTheList() {
    var meal = proposed(dinner + [("gravy", 10, nil)])
    #expect(meal.problem == .notInFoodList("satay sauce"))
    #expect(throws: PhotoMeal.Refusal.problem(.notInFoodList("satay sauce"))) { try meal.foods() }
    meal.finish()
    #expect(meal.state != .given)
  }

  @Test func givesItsFoodsOnceEveryOneIsKnown() throws {
    var meal = proposed(dinner)
    meal.remove(meal.rows[1].id)
    #expect(meal.problem == nil)
    #expect(try meal.foods().map(\.amount) == ["1 cup, 190 g"])
    #expect(try meal.foods().map(\.energy) == [kilojoules(1254)])
    meal.finish()
    #expect(meal.state == .given)
    #expect(throws: PhotoMeal.Refusal.notProposed) { try meal.foods() }
    #expect(meal.total == .zero)
  }

  @Test func saysWhatTheMealItselfRefuses() {
    var meal = proposed()
    meal.remove(meal.rows[0].id)
    #expect(meal.problem == .meal(.noFoods))
    for _ in 0...30 { meal.add(Portion.first(of: rice, grams: 190)) }
    #expect(meal.problem == .meal(.tooManyFoods))
    meal = proposed([("oil", 2000, oil), ("more oil", 2000, oil)])
    #expect(meal.problem == .meal(.tooMuchEnergy))
  }

  @Test func stepsOneServeOrTenGrams() {
    var meal = proposed([("rice", 190, rice), ("loose", 25, loose)])
    let (cups, weighed) = (meal.rows[0].id, meal.rows[1].id)
    #expect(!meal.rows[0].canLower && meal.rows[0].canRaise)
    meal.lower(cups)
    meal.raise(cups)
    meal.lower(weighed)
    #expect(amounts(meal) == ["2 × 1 cup, 190 g", "20 g"])
    meal.lower(weighed)
    meal.lower(weighed)
    #expect(amounts(meal) == ["2 × 1 cup, 190 g", "10 g"])
    #expect(!meal.rows[1].canLower)
  }

  @Test func cannotBeRaisedPastTheLimits() {
    var meal = proposed([("oil", 2000, oil)])
    let id = meal.rows[0].id
    // 9 cups is just under what a meal can have.
    #expect(!meal.rows[0].canRaise)
    let before = meal
    meal.raise(id)
    #expect(meal.rows == before.rows)
  }

  @Test func takesAPortionOrAFoodForARow() throws {
    var meal = proposed(dinner)
    let sauce = meal.rows[1].id
    meal.choose(loose, for: sauce)
    #expect(amounts(meal) == ["1 cup, 190 g", "40 g"])
    #expect(meal.rows[1].id == sauce && meal.problem == nil)
    meal.set(try Portion(of: rice, .grams(55)), for: sauce)
    #expect(amounts(meal) == ["1 cup, 190 g", "55 g"])
    // The grams seen are still what a different food starts from.
    meal.choose(rice, for: sauce)
    #expect(amounts(meal) == ["1 cup, 190 g", "40 g"])
    meal.add(try Portion(of: loose, .grams(70)))
    meal.choose(rice, for: meal.rows[2].id)
    #expect(amounts(meal).last == "70 g")
  }

  @Test func isUnavailableWithNoFoodOrAFailedRead() {
    #expect(proposed([]).state == .unavailable(.noFoodFound))
    let failures: [(any Error, PhotoMeal.Reason)] = [
      (TimedOut(), .tookTooLong), (UnreadablePicture(), .unreadablePicture),
      (RecogniserUnavailable(), .notAvailable),
    ]
    for (error, reason) in failures {
      var meal = PhotoMeal()
      meal.failed(error, for: meal.attempt)
      #expect(meal.state == .unavailable(reason))
    }
    var meal = PhotoMeal()
    meal.failed(CancellationError(), for: meal.attempt)
    #expect(meal.state == .analysing)
  }

  @Test func followsTheMovesOfADraft() {
    var meal = proposed([])
    let first = meal.attempt
    meal.retake()
    #expect(meal.state == .analysing && meal.attempt != first)
    meal.add(Portion.first(of: rice, grams: 1))
    #expect(meal.rows.isEmpty && meal.problem == nil)
    meal.discard()
    meal.found(matched(dinner), for: meal.attempt)
    #expect(meal.state == .discarded)
  }
}

private let dishes = [rice, oil, loose, food("Water", per100: 0)]

/// Any one change the person can make.
private func edit(_ meal: inout PhotoMeal, _ random: inout SeededGenerator) throws {
  let id = meal.rows.randomElement(using: &random)?.id ?? UUID()
  let dish = dishes.randomElement(using: &random)!
  let grams = Int.random(in: 1...10_000, using: &random)
  switch Int.random(in: 0..<6, using: &random) {
  case 0: meal.raise(id)
  case 1: meal.lower(id)
  case 2: meal.choose(dish, for: id)
  case 3: if let portion = try? Portion(of: dish, .grams(grams)) { meal.set(portion, for: id) }
  case 4: meal.remove(id)
  default: meal.add(Portion.first(of: dish, grams: grams))
  }
}

private func anyMeal(_ random: inout SeededGenerator) -> PhotoMeal {
  let count = Int.random(in: 1...6, using: &random)
  return proposed(
    (0..<count).map { index in
      (
        "food \(index)", Int.random(in: -1...3000, using: &random),
        Bool.random(using: &random) ? dishes.randomElement(using: &random)! : nil
      )
    })
}

struct PhotoMealPropertyTests {
  @Test func theTotalIsTheSumOfWhatIsShownAfterAnyEdits() throws {
    let holds = try checkProperty { random in
      var meal = anyMeal(&random)
      for _ in 0..<20 {
        try edit(&meal, &random)
        let shown = meal.rows.compactMap(\.energy).reduce(.zero, +)
        guard meal.total == shown else { return false }
        if let foods = try? meal.foods(), foods.energy != shown { return false }
      }
      return true
    }
    #expect(holds)
  }

  @Test func aBiggerPortionNeverHasLessEnergy() {
    let holds = checkProperty { random in
      let dish = dishes.randomElement(using: &random)!
      var meal = proposed([("x", .random(in: 1...2000, using: &random), dish)])
      let id = meal.rows[0].id
      for _ in 0..<30 {
        let before = meal.rows[0].portion!
        let raise = Bool.random(using: &random)
        if raise { meal.raise(id) } else { meal.lower(id) }
        let after = meal.rows[0].portion!
        let grew = after.tenthsOfAGram - before.tenthsOfAGram
        guard raise ? grew >= 0 : grew <= 0 else { return false }
        guard raise ? after.energy >= before.energy : after.energy <= before.energy else {
          return false
        }
      }
      return true
    }
    #expect(holds)
  }

  @Test func aFoodNotInTheListIsNeverSaved() throws {
    let holds = try checkProperty { random in
      var meal = anyMeal(&random)
      for _ in 0..<20 {
        try edit(&meal, &random)
        let unknown = meal.rows.contains { $0.portion == nil }
        let foods = try? meal.foods()
        if unknown && foods != nil { return false }
        if let foods, foods.count != meal.rows.count { return false }
        var copy = meal
        copy.finish()
        guard (copy.state == .given) == (foods != nil) else { return false }
      }
      return true
    }
    #expect(holds)
  }

  @Test func aLateAnswerChangesNothing() {
    let holds = checkProperty { random in
      var meal = PhotoMeal()
      var old: [PhotoMeal.Attempt] = []
      for _ in 0..<20 {
        switch Int.random(in: 0..<4, using: &random) {
        case 0: meal.found([], for: meal.attempt)
        case 1: meal.found(matched(dinner), for: meal.attempt)
        case 2:
          let attempt = meal.attempt
          meal.retake()
          if meal.attempt != attempt { old.append(attempt) }
        default: meal.failed(TimedOut(), for: meal.attempt)
        }
        guard let late = old.randomElement(using: &random) else { continue }
        let (state, attempt) = (meal.state, meal.attempt)
        meal.found(matched(dinner), for: late)
        meal.failed(UnreadablePicture(), for: late)
        guard meal.state == state, meal.attempt == attempt else { return false }
      }
      return true
    }
    #expect(holds)
  }
}
