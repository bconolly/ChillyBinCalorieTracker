import Foundation
import TestSupport
import Testing

@testable import Tracking

private let noon = FixedClock(
  now: instant("2026-12-29T01:00:00Z"), timeZone: zone("Australia/Sydney"))

private func meal(
  _ name: String, _ kilojoules: Int, at seconds: Double, id: UUID = UUID()
) throws -> Meal {
  try Meal(
    id: id, name: name, energy: #require(Energy(kilojoules: kilojoules)), day: noon.today,
    loggedAt: noon.now + seconds)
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
  return Meal.saved(
    id: UUID(), name: name, energy: energy, day: noon.today,
    loggedAt: noon.now + Double(Int.random(in: 0...6, using: &random)))!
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
      Meal.saved(
        id: UUID(), name: " Toast\n", energy: .zero, day: noon.today, loggedAt: noon.now))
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
    let log = TodayLog(clock: noon) { store }
    let toast = try meal("Toast", 800, at: 1)
    try await log.save(toast)
    #expect(try await log.recentMeals() == [toast])
  }

  @Test func saysWhenTheyCannotBeRead() async {
    let log = TodayLog(clock: noon) { FullStore() }
    await #expect(throws: StoreError.unreadableData) { try await log.recentMeals() }
  }
}

struct MealAgainTests {
  private let later = FixedClock(
    now: instant("2026-12-30T01:00:00Z"), timeZone: zone("Australia/Sydney"))

  /// 800 kJ shows as 191 Cal, which reads back as 799 kJ.
  @Test func isLoggedAsANewMealOfNowKeepingWhatWasNotChanged() throws {
    let old = try meal("Toast", 800, at: 0)
    let again = MealAgain(old, unit: .calories)
    #expect(again.typed.name == "Toast")
    #expect(again.typed.energy == "191")
    let new = try again.meal(clock: later)
    #expect((new.name, new.energy.kilojoules) == ("Toast", 800))
    #expect((new.day, new.loggedAt) == (later.today, later.now))
    #expect(new.id != old.id)
    #expect(try again.meal(clock: later).id == new.id)
  }

  @Test func takesWhatIsChanged() throws {
    var again = MealAgain(try meal("Toast", 800, at: 0), unit: .kilojoules)
    again.typed.name = "Jam"
    again.typed.energy = "900"
    let new = try again.meal(clock: later)
    #expect((new.name, new.energy.kilojoules) == ("Jam", 900))
  }

  @Test func saysWhatIsWrong() throws {
    var again = MealAgain(try meal("Toast", 800, at: 0), unit: .calories)
    again.typed.name = ""
    again.typed.energy = ""
    #expect(throws: TypedMeal.Problems(name: .noName, energy: .missing)) {
      try again.meal(clock: later)
    }
  }
}
