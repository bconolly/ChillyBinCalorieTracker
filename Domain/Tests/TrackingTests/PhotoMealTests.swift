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

private func onePiece(_ food: Food) -> FirstServe {
  FirstServe(.serve(food.usualServe), isOnePiece: true)
}

private func matched(_ seen: [(String, Int, Food?)]) -> [MatchedFood] {
  let foods = SeenFoods(seen.map { SeenFood(name: $0.0, count: $0.1) }).foods
  return zip(foods, seen).map { food, given in
    MatchedFood(seen: food, food: given.2, serve: given.2.map(onePiece))
  }
}

private func proposed(_ seen: [(String, Int, Food?)] = [("rice", 1, rice)]) -> PhotoMeal {
  var meal = PhotoMeal()
  meal.found(matched(seen), for: meal.attempt)
  return meal
}

private let dinner: [(String, Int, Food?)] = [("rice", 1, rice), ("satay sauce", 2, nil)]

private func amounts(_ meal: PhotoMeal) -> [String] {
  meal.rows.map { $0.portion?.amountText ?? "? \($0.name)" }
}

struct FirstPortionTests {
  @Test(arguments: [
    (Int.min, "1 cup, 190 g"), (1, "1 cup, 190 g"), (2, "2 × 1 cup, 190 g"),
    (10, "10 × 1 cup, 190 g"), (11, "2090 g"), (20, "3800 g"), (.max, "3800 g"),
  ])
  func isTheCountOfServesUpToTenOrElseAWeight(count: Int, text: String) {
    let portion = Portion.first(of: rice, count: count, serve: onePiece(rice))
    #expect(portion.amountText == text)
  }

  @Test func isTheCountOfTheServeNamedForTheName() {
    let slice = FoodServe(label: "1 slice", tenthsOfAGram: 330)
    let bread = food("Bread", serves: [cup, slice])
    let slices = Portion.first(
      of: bread, count: 2, serve: FirstServe(.serve(slice), isOnePiece: true))
    #expect(slices.amount == .serves(slice, count: 2))
    let plates = Portion.first(
      of: loose, count: 2, serve: FirstServe(.grams(250), isOnePiece: false))
    #expect(plates.amount == .grams(500))
  }

  @Test func isAWeightWhereTheFoodHasNoUsualServe() {
    #expect(Portion.first(of: loose, count: 3).amount == .grams(300))
    #expect(Portion.first(of: loose, count: 8, serve: onePiece(loose)).amount == .grams(800))
  }

  @Test func isNeverMoreThanAMeal() {
    let most = Energy.mostPerMeal.kilojoules
    let drum = food(
      "Drum", per100: 3700, serves: [FoodServe(label: "1 drum", tenthsOfAGram: 23_500)])
    for count in [1, 20] {
      let portion = Portion.first(of: drum, count: count, serve: onePiece(drum))
      #expect(portion.energy.kilojoules <= most && portion.energy.kilojoules > most - 40)
    }
    let water = food("Water", per100: 0, serves: drum.serves)
    #expect(Portion.first(of: water, count: 20, serve: onePiece(water)).amount == .grams(10_000))
  }
}

struct PhotoMealTests {
  @Test func showsTheFoodsSeenInOrder() {
    let meal = proposed(dinner)
    #expect(amounts(meal) == ["1 cup, 190 g", "? Satay sauce"])
    #expect(meal.rows.map(\.name) == ["Rice", "Satay sauce"])
    #expect(Set(meal.rows.map(\.id)).count == 2)
    #expect(meal.total == kilojoules(1254))
    #expect(meal.rows[1].energy == nil)
  }

  @Test func cannotBeSavedWithAFoodNotInTheList() {
    var meal = proposed(dinner + [("gravy", 10, nil)])
    #expect(meal.problem == .notInFoodList("Satay sauce"))
    #expect(throws: PhotoMeal.Refusal.problem(.notInFoodList("Satay sauce"))) { try meal.foods() }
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
    // Matched four times over, as one photo names no more than a meal can have.
    var meal = PhotoMeal()
    let eight = matched((1...8).map { ("rice \($0)", 1, rice) })
    meal.found(eight + eight + eight + eight, for: meal.attempt)
    #expect(meal.problem == .meal(.tooManyFoods))
    meal = proposed([("oil", 9, oil), ("more oil", 9, oil)])
    #expect(meal.problem == .meal(.tooMuchEnergy))
  }

  @Test func hasNothingToCheckOnceEveryFoodIsRemoved() {
    var meal = proposed(dinner)
    let first = meal.attempt
    meal.remove(meal.rows[0].id)
    #expect(meal.rows.count == 1)
    meal.remove(meal.rows[0].id)
    #expect(meal.state == .unavailable(.allRemoved))
    #expect(meal.problem == nil && meal.total == .zero)
    #expect(throws: PhotoMeal.Refusal.notProposed) { try meal.foods() }
    meal.retake()
    #expect(meal.state == .analysing && meal.attempt != first)
  }

  @Test func keepsTheNameSeenWhateverFoodTheRowIs() {
    var meal = proposed([("toasties", 1, rice)])
    #expect(meal.rows[0].seenName == "Toasties" && meal.rows[0].name == "Rice")
    meal.choose(oil, for: meal.rows[0].id)
    #expect(meal.rows[0].seenName == "Toasties" && meal.rows[0].name == "Oil")
  }

  @Test func stepsOneServeOrTenGrams() {
    var meal = proposed([("rice", 1, rice), ("loose", 1, loose)])
    meal.set(try! Portion(of: loose, .grams(30)), for: meal.rows[1].id)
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
    var meal = proposed([("oil", 9, oil)])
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
    #expect(amounts(meal) == ["1 cup, 190 g", "200 g"])
    #expect(meal.rows[1].id == sauce && meal.problem == nil)
    meal.set(try Portion(of: rice, .grams(55)), for: sauce)
    #expect(amounts(meal) == ["1 cup, 190 g", "55 g"])
    // The count seen is still what a different food starts from.
    meal.choose(rice, for: sauce)
    #expect(amounts(meal) == ["1 cup, 190 g", "2 × 1 cup, 190 g"])
    // A food given by weight had a count all the same, which the next one chosen takes up.
    var weighed = proposed([("rice", 3, rice)])
    let row = weighed.rows[0].id
    weighed.set(try Portion(of: loose, .grams(70)), for: row)
    weighed.choose(loose, for: row)
    #expect(amounts(weighed) == ["300 g"])
  }

  @Test func aChoiceTakenLeavesTheFormerFoodAmongTheOthers() {
    var meal = chosen([rice, oil, loose])
    let id = meal.rows[0].id
    #expect(amounts(meal) == ["2 × 1 cup, 190 g"])
    #expect(meal.rows[0].otherChoices.map(\.food) == [oil, loose])
    meal.take(meal.rows[0].otherChoices[1], for: id)
    #expect(meal.rows[0].name == "Loose" && meal.rows[0].seenName == "Pie")
    #expect(meal.rows[0].otherChoices.map(\.food) == [rice, oil])
    // Its own serve, and the count seen.
    #expect(meal.rows[0].portion == Portion.first(of: loose, count: 2, serve: onePiece(loose)))
  }

  @Test func theChoicesGoOnceAFoodThatIsNoneOfThemIsChosen() throws {
    var meal = chosen([rice, oil])
    let id = meal.rows[0].id
    meal.raise(id)
    meal.lower(id)
    meal.set(try Portion(of: rice, .grams(55)), for: id)
    meal.choose(oil, for: id)
    #expect(meal.rows[0].otherChoices.map(\.food) == [rice])
    var typed = meal
    meal.choose(loose, for: id)
    meal.choose(rice, for: id)
    #expect(meal.rows[0].otherChoices.isEmpty)
    typed.set(try Portion(of: loose, .grams(55)), for: id)
    #expect(typed.rows[0].otherChoices.isEmpty)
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
    meal.set(Portion.first(of: rice, count: 1), for: UUID())
    #expect(meal.rows.isEmpty && meal.problem == nil)
    meal.discard()
    meal.found(matched(dinner), for: meal.attempt)
    #expect(meal.state == .discarded)
  }
}

private let dishes = [rice, oil, loose, food("Water", per100: 0)]

private func choice(_ food: Food) -> PhotoMeal.Choice {
  PhotoMeal.Choice(name: food.name, food: food, serve: onePiece(food))
}

/// A meal of one food asked about, with these choices.
private func chosen(_ foods: [Food], count: Int = 2) -> PhotoMeal {
  var found = matched([("pie", count, nil)])
  found[0].choices = foods.map(choice)
  var meal = PhotoMeal()
  meal.found(found, for: meal.attempt)
  return meal
}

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
  case 4: meal.take(choice(dish), for: id)
  default: meal.remove(id)
  }
}

private func anyMeal(_ random: inout SeededGenerator) -> PhotoMeal {
  let count = Int.random(in: 1...6, using: &random)
  return proposed(
    (0..<count).map { index in
      (
        "food \(index)", Int.random(in: -1...30, using: &random),
        Bool.random(using: &random) ? dishes.randomElement(using: &random)! : nil
      )
    })
}

struct PortionStepTests {
  @Test(arguments: [
    (130, 150, 100), (100, 150, 90), (90, 100, 80), (95, 100, 90), (105, 150, 100),
    (400, 450, 350), (10, 20, nil), (5, 10, nil), (15, 20, 10),
  ])
  func stepsTenGramsBelowAHundredAndFiftyFromThere(from: Int, up: Int, down: Int?) throws {
    var meal = proposed([("loose", 1, loose)])
    let id = meal.rows[0].id
    meal.set(try Portion(of: loose, .grams(from)), for: id)
    #expect(meal.rows[0].canLower == (down != nil))
    var raised = meal
    raised.raise(id)
    #expect(amounts(raised) == ["\(up) g"])
    meal.lower(id)
    #expect(amounts(meal) == ["\(down ?? from) g"])
  }

  @Test func raisingThenLoweringReturnsAndRaisingAlwaysAdds() throws {
    let holds = try checkProperty { random in
      let start =
        Bool.random(using: &random)
        ? Int.random(in: 1...9, using: &random) * 10 : Int.random(in: 2...199, using: &random) * 50
      var meal = proposed([("water", 1, dishes[3])])
      let id = meal.rows[0].id
      meal.set(try Portion(of: dishes[3], .grams(start)), for: id)
      var back = meal
      back.raise(id)
      guard back.rows[0].portion!.tenthsOfAGram > start * 10 else { return false }
      back.lower(id)
      return amounts(back) == amounts(meal)
    }
    #expect(holds)
  }
}

/// The energy a photo of one of this is offered as, and in what amount.
private func offered(_ name: String, count: Int = 1) throws -> PhotoMeal {
  let matcher = FoodMatcher(search: FoodSearch(foods: try FoodTable.bundled().foods))
  var meal = PhotoMeal()
  let seen = SeenFoods([SeenFood(name: name, count: count)])
  meal.found(matcher.matched(seen), for: meal.attempt)
  return meal
}

private func tableFood(_ id: String) throws -> Food {
  try #require(try FoodTable.bundled().foods.first { $0.id == id })
}

struct ListedServeInAMealTests {
  @Test func offersTheServeOfTheName() throws {
    #expect(amounts(try offered("spaghetti bolognese")) == ["400 g"])
  }

  @Test func offersTheListsServeForAFoodChosenByHand() throws {
    var meal = try offered("unicorn", count: 2)
    let row = meal.rows[0].id
    meal.choose(try tableFood("F006346"), for: row)
    #expect(amounts(meal) == ["800 g"])
    meal.choose(rice, for: row)
    #expect(amounts(meal) == ["2 × 1 cup, 190 g"])
    var many = try offered("unicorn", count: 6)
    many.choose(try tableFood("F006346"), for: many.rows[0].id)
    #expect(amounts(many) == ["400 g"])
  }

  @Test func offersTheUsualServeForAListedIdUnderAnotherName() throws {
    let listed = try tableFood("F006346")
    let other = Food(
      id: listed.id, name: "Another name", energyPer100g: listed.energyPer100g, serves: [cup])
    var meal = try offered("unicorn")
    meal.choose(other, for: meal.rows[0].id)
    #expect(amounts(meal) == ["1 cup, 190 g"])
  }

  @Test func roundsTenthsOfAGramToTheNearestGram() {
    // 11 of 14.5 g is 159.5 g.
    let bite = FoodServe(label: "1 bite", tenthsOfAGram: 145)
    let serve = FirstServe(.serve(bite), isOnePiece: true)
    let portion = Portion.first(of: food("Bite", serves: [bite]), count: 11, serve: serve)
    #expect(portion.amount == .grams(160))
  }

  @Test(arguments: [(3, "3 × 1 cup, 190 g"), (4, "1 cup, 190 g"), (20, "1 cup, 190 g")])
  func takesACountAboveThreeOfAServeThatHoldsManyAsOne(count: Int, text: String) {
    #expect(Portion.first(of: rice, count: count).amountText == text)
  }
}

struct UnlistedNameTests {
  @Test(arguments: [
    ("satay sauce", "Satay sauce"), ("Satay sauce", "Satay sauce"), ("éclair", "Éclair"),
    ("7 layer dip", "7 layer dip"),
  ])
  func startsWithACapital(seen: String, shown: String) {
    let meal = proposed([(seen, 1, nil)])
    #expect(meal.rows.map(\.name) == [shown])
    #expect(meal.problem == .notInFoodList(shown))
  }

  @Test func changesNothingButTheStartAndNothingASecondTime() {
    let holds = checkProperty { random in
      let letters = "abcXYZ éßǆ-'7"
      let name = String(
        (0..<Int.random(in: 1...12, using: &random)).map { _ in
          letters.randomElement(using: &random)!
        })
      // As a recogniser's answer is cut down, which may leave nothing.
      guard let seen = SeenFoods([SeenFood(name: name, count: 1)]).foods.first else { return true }
      let shown = proposed([(name, 1, nil)]).rows[0].name
      let start = shown.prefix(shown.count - seen.name.dropFirst().count)
      return shown.hasSuffix(seen.name.dropFirst()) && String(start) == start.uppercased()
        && proposed([(shown, 1, nil)]).rows.map(\.name) == [shown]
    }
    #expect(holds)
  }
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
      var meal = proposed([("x", .random(in: 1...20, using: &random), dish)])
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
