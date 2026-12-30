import Foundation
import TestSupport
import Testing

@testable import Tracking

private func meal(
  _ name: String, _ kilojoules: Int, at seconds: Double, id: UUID = UUID()
) throws -> Meal {
  try Meal(
    id: id, name: name, energy: #require(Energy(kilojoules: kilojoules)), day: sydneyNoon.today,
    loggedAt: sydneyNoon.now + seconds, type: .lunch)
}

private func names(_ meals: [Meal], in unit: EnergyUnit = .calories) -> [String] {
  TrackerData(meals: meals, unit: .success(unit)).recentMeals.map(\.name)
}

/// What a row of the list reads as, which no two rows may share.
private func reads(_ meal: Meal, in unit: EnergyUnit) -> String {
  let name = meal.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  return "\(name)|\(meal.energy.figure(in: unit))"
}

/// Few names, energies and instants, so that repeats and ties are common.
private func logged(_ random: inout SeededGenerator) -> Meal {
  let name = ["Toast", "toast", " TOAST ", "Jam", "Crème", "Cre\u{300}me", "Soup", "Egg", "Pie"]
    .randomElement(using: &random)!
  let energy = Energy(kilojoules: [0, 334, 335, 336, 800, 801].randomElement(using: &random)!)!
  return Meal.savedWithoutType(
    id: UUID(), name: name, energy: energy, day: sydneyNoon.today,
    loggedAt: sydneyNoon.now + Double(Int.random(in: 0...6, using: &random)),
    timeZone: sydneyNoon.timeZone)!
}

struct RecentMealsTests {
  @Test func listsTheNewestFiveFirst() throws {
    let meals = try (1...7).map { try meal("Meal \($0)", 100, at: Double($0)) }
    #expect(names(meals.shuffled()) == ["Meal 7", "Meal 6", "Meal 5", "Meal 4", "Meal 3"])
  }

  @Test func aMealLoggedAgainIsListedOnceAsItWasLastLogged() throws {
    let first = try meal("Toast", 800, at: 1)
    let jam = try meal("Jam", 200, at: 2)
    let again = try meal("toast", 800, at: 3)
    #expect(TrackerData(meals: [first, jam, again]).recentMeals == [again, jam])
  }

  @Test func theSameNameWithAnotherEnergyIsAnotherMeal() throws {
    let meals = [try meal("Toast", 800, at: 1), try meal("Toast", 400, at: 2)]
    #expect(TrackerData(meals: meals).recentMeals == meals.reversed())
  }

  /// 334 and 336 kJ are both 80 Cal, so in Calories two rows would read the same.
  @Test func energyIsTheSameWhenItReadsTheSameInTheShownUnit() throws {
    let meals = [try meal("Bread", 334, at: 1), try meal("Bread", 336, at: 2)]
    #expect(names(meals) == ["Bread"])
    #expect(names(meals, in: .kilojoules) == ["Bread", "Bread"])
  }

  /// A store may hold a name with space round it, which a meal typed now cannot have.
  @Test func spaceRoundASavedNameMakesNoDifference() throws {
    let old = try #require(
      Meal.savedWithoutType(
        id: UUID(), name: " Toast\n", energy: .zero, day: sydneyNoon.today,
        loggedAt: sydneyNoon.now,
        timeZone: sydneyNoon.timeZone))
    let new = try meal("Toast", 0, at: 1)
    #expect(TrackerData(meals: [old, new]).recentMeals == [new])
  }

  @Test func mealsLoggedAtTheSameInstantKeepOneOrder() throws {
    let meals = try (1...3).map {
      try meal(
        "Meal \($0)", 100, at: 0,
        id: #require(UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)")))
    }
    for _ in 0..<20 {
      #expect(names(meals.shuffled()) == ["Meal 3", "Meal 2", "Meal 1"])
    }
  }

  @Test func anyMealsGiveAtMostFiveDifferentOnesNewestFirstEachOfThemLogged() {
    #expect(
      checkProperty { random in
        let meals = (0..<Int.random(in: 0...20, using: &random)).map { _ in logged(&random) }
        let unit = EnergyUnit.allCases.randomElement(using: &random)!
        let data = TrackerData(meals: meals, unit: .success(unit))
        let recent = data.recentMeals
        let rows = recent.map { reads($0, in: unit) }
        let all = Set(meals.map { reads($0, in: unit) })
        // Nothing left out is newer than what is listed, unless it reads as something listed.
        let oldest = recent.last?.loggedAt ?? .distantPast
        let isComplete =
          recent.count == min(all.count, 5)
          && meals.allSatisfy { rows.contains(reads($0, in: unit)) || $0.loggedAt <= oldest }
        // The newest of those that read the same is the one listed.
        let isLatest = recent.allSatisfy { shown in
          meals.allSatisfy {
            reads($0, in: unit) != reads(shown, in: unit) || $0.loggedAt <= shown.loggedAt
          }
        }
        return Set(rows).count == rows.count && recent.allSatisfy(meals.contains) && isComplete
          && isLatest && zip(recent, recent.dropFirst()).allSatisfy { $0.loggedAt >= $1.loggedAt }
          && TrackerData(meals: meals.shuffled(using: &random), unit: .success(unit)).recentMeals
            == recent
      })
  }
}

@MainActor struct RecentMealsLogTests {
  @Test func readsThemFromTheStore() async throws {
    let store = InMemoryTrackerStore()
    let log = TodayLog(clock: sydneyNoon) { store }
    let toast = try meal("Toast", 800, at: 1)
    try await log.save(toast)
    #expect(try await log.recentMeals() == [toast])
  }

  @Test func saysWhenTheyCannotBeRead() async {
    let log = TodayLog(clock: sydneyNoon) { FullStore() }
    await #expect(throws: StoreError.unreadableData) { try await log.recentMeals() }
  }
}

/// A recent meal of one food fills the form in with it.
private func filled(_ meal: Meal, _ unit: EnergyUnit = .calories) -> TypedMeal {
  TypedMeal(filledWith: meal.foods[0], unit: unit)
}

struct MealAgainTests {
  private let later = FixedClock(
    now: instant("2026-12-30T01:00:00Z"), timeZone: zone("Australia/Sydney"))

  /// 800 kJ shows as 191 Cal, which reads back as 799 kJ.
  @Test func isLoggedAsANewMealOfNowKeepingWhatWasNotChanged() throws {
    let old = try meal("Toast", 800, at: 0)
    let typed = filled(old)
    #expect(typed.name == "Toast")
    #expect(typed.energy == "191")
    var builder = MealBuilder(clock: later, logged: [])
    try builder.add(typed.food(over: old.foods[0]))
    let new = try builder.meal(clock: later)
    #expect((new.name, new.energy.kilojoules) == ("Toast", 800))
    #expect((new.day, new.loggedAt) == (later.today, later.now))
    #expect(new.id != old.id)
    #expect(try builder.meal(clock: later).id == new.id)
  }

  @Test func takesWhatIsChanged() throws {
    let old = try meal("Toast", 800, at: 0)
    var typed = filled(old, .kilojoules)
    typed.name = "Jam"
    typed.energy = "900"
    let new = try typed.food(over: old.foods[0])
    #expect((new.name, new.energy.kilojoules) == ("Jam", 900))
  }

  @Test func saysWhatIsWrong() throws {
    let old = try meal("Toast", 800, at: 0)
    var typed = filled(old)
    typed.name = ""
    typed.energy = ""
    #expect(throws: TypedMeal.Problems(name: .noName, energy: .missing)) {
      try typed.food(over: old.foods[0])
    }
  }
}

private func food(_ name: String, amount: String = "", kilojoules: Int = 400) throws -> MealFood {
  try MealFood(name: name, amount: amount, energy: #require(Energy(kilojoules: kilojoules)))
}

private func meal(of foods: [MealFood]) throws -> Meal {
  try Meal(type: .lunch, foods: foods, clock: sydneyNoon)
}

/// A meal of several foods is listed by its foods, and keeps them all.
struct RecentMealsOfFoodsTests {
  @Test func differentFoodsMakeAnotherMealThoughTheirNamesJoinAlike() throws {
    let one = try meal(of: [food("Toast and Jam", kilojoules: 800)])
    let two = try meal(of: [food("Toast"), food("Jam")])
    #expect(TrackerData(meals: [one, two]).recentMeals.count == 2)
    // Rows show neither amounts nor how the energy is shared out.
    let again = try meal(of: [
      food("toast", amount: "2 slices", kilojoules: 700), food("JAM", kilojoules: 100),
    ])
    #expect(TrackerData(meals: [one, two, again]).recentMeals.count == 2)
  }

  @Test func loggedAgainUntouchedItKeepsEveryFood() throws {
    let long = String(repeating: "a", count: Meal.longestName)
    let old = try meal(of: [food(long, amount: "150 g"), food("Jam")])
    let new = try built(old.foods, clock: sydneyNoon)
    #expect(new.foods == old.foods)
    #expect(new.type == .lunch)
    #expect(new.id != old.id)
  }

  @Test func anUntouchedEditOfSeveralFoodsIsTheSameMeal() throws {
    let holds = try checkProperty { random in
      let foods = try (0..<Int.random(in: Rules.foodsInAMeal, using: &random)).map { _ in
        try food(
          ["Toast", String(repeating: "a", count: Meal.longestName)].randomElement(using: &random)!,
          kilojoules: .random(in: 0...2000, using: &random))
      }
      let old = try meal(of: foods)
      let unit = EnergyUnit.allCases.randomElement(using: &random)!
      var builder = MealBuilder(changing: old)
      try retype(&builder, at: .random(in: foods.indices, using: &random), unit: unit)
      return try builder.meal(clock: sydneyNoon) == old
    }
    #expect(holds)
  }

  @Test func loggedAgainWithNoTimeItSaysSo() throws {
    let old = try meal(of: [food("Toast"), food("Jam")])
    let noTime = FixedClock(
      now: Date(timeIntervalSince1970: .nan), timeZone: sydneyNoon.timeZone)
    #expect(throws: Meal.FoodsRefusal.noTime) { try built(old.foods, clock: noTime) }
  }
}

/// 7 am in Sydney.
private let sydneyMorning = FixedClock(
  now: instant("2026-12-28T20:00:00Z"), timeZone: zone("Australia/Sydney"))

/// The ways of logging one meal fill its type in from the time and what is logged today.
struct FilledInTypeTests {
  @Test(arguments: [([], MealType.breakfast), ([.breakfast], .snack)] as [([MealType], MealType)])
  func isThatOfNowUnlessLoggedToday(logged: [MealType], type: MealType) throws {
    var typed = TypedMeal()
    typed.name = "Toast"
    typed.energy = "200"
    let bread = Food(
      id: "F1", name: "Bread", energyPer100g: try #require(Energy(kilojoules: 1000)),
      serves: [FoodServe(label: "1 slice", tenthsOfAGram: 300)])
    let lunch = try meal(of: [food("Soup")])
    var renamed = filled(lunch)
    renamed.name = "Stew"
    let foods = try [
      [typed.food()], [PortionDraft(bread).portion().mealFood()], lunch.foods,
      [renamed.food(over: lunch.foods[0])],
    ]
    let types = try foods.map {
      try built($0, clock: sydneyMorning, logged: Set(logged)).type
    }
    #expect(types == Array(repeating: type, count: 4))
  }
}

/// A meal logged again is the person's own, so its foods are not checked as new ones are.
struct LogAgainAsSavedTests {
  private func saved(_ foods: [MealFood]) throws -> Meal {
    try #require(
      Meal.saved(
        id: UUID(), type: .lunch, foods: foods, day: sydneyNoon.today, loggedAt: sydneyNoon.now))
  }

  @Test func keepsFoodsThatCouldNotBeEnteredNow() throws {
    let odd = try #require(
      MealFood.saved(
        name: "two\nlines", amount: String(repeating: "a", count: 300), energy: .zero))
    let old = try saved([odd, food("Jam")])
    let new = try built(old.foods, clock: sydneyNoon)
    #expect(new.foods == old.foods)
    let alone = try saved([odd])
    #expect(try filled(alone).food(over: odd) == odd)
  }

  @Test func saysWhenItHasTooManyFoods() throws {
    let old = try saved(Array(repeating: food("Jam"), count: 31))
    #expect(throws: Meal.FoodsRefusal.tooManyFoods) { try built(old.foods, clock: sydneyNoon) }
  }

  @Test func aNewNameKeepsAOneFoodMealsAmount() throws {
    let old = try meal(of: [food("Toast", amount: "2 slices", kilojoules: 800)])
    let expected = try [food("Rye toast", amount: "2 slices", kilojoules: 800)]
    var again = filled(old)
    again.name = "Rye toast"
    #expect(try [again.food(over: old.foods[0])] == expected)
    var builder = MealBuilder(changing: old)
    try retype(&builder) { $0.name = "Rye toast" }
    let changed = try builder.meal(clock: sydneyNoon)
    #expect(changed.foods == expected)
    #expect((changed.id, changed.type, changed.loggedAt) == (old.id, old.type, old.loggedAt))
  }
}
