import Foundation
import TestSupport
import Testing

@testable import Tracking

private let at = Date(timeIntervalSince1970: 1000)

private func food(_ name: String = "Toast", calories: Int = 100, amount: String = "") throws
  -> MealFood
{
  try MealFood(name: name, amount: amount, energy: Energy(calories: calories)!)
}

private func saved(
  _ name: String = "Breakfast", _ foods: [MealFood]? = nil, id: UUID = UUID(), used: Date = at
) throws -> SavedMeal {
  try SavedMeal(id: id, name: name, foods: foods ?? [food()], lastUsed: used)
}

private func anySaved(_ random: inout SeededGenerator) -> SavedMeal {
  let names = ["Toast", "Crème brûlée", "寿司", "👩‍🍳 special", "O'Brien; --"]
  let foods = (0..<Int.random(in: 1...6, using: &random)).map { _ in
    try! MealFood(
      name: names.randomElement(using: &random)!,
      amount: (names + [""]).randomElement(using: &random)!,
      energy: Energy(kilojoules: .random(in: 0...10_000, using: &random))!)
  }
  // Few instants, so that some share one.
  return try! SavedMeal(
    id: UUID(), name: names.randomElement(using: &random)!, foods: foods,
    lastUsed: Date(timeIntervalSince1970: Double(Int.random(in: 0...5, using: &random)) * 1000.1))
}

struct KeptMealTests {
  @Test(arguments: [
    (["Toast"], "Toast"), (["Toast", "Banana"], "Toast and Banana"),
    (["Toast, white", "Jam", "Banana"], "Toast, white; Jam and Banana"),
  ])
  func listsItsFoodsAsAMealOfThemIsNamed(names: [String], listed: String) throws {
    #expect(try saved("Work lunch", names.map { try food($0) }).foodNames == listed)
  }

  @Test(
    arguments: [
      ("Toast", ["Toast"], nil), ("toast", ["Toast"], nil),
      ("Toast and banana", ["Toast", "Banana"], nil),
      ("Breakfast", ["Toast"], "Toast"), ("Toast", ["Toast, white"], "Toast, white"),
    ] as [(String, [String], String?)])
  func saysItsFoodsUnderItsNameUnlessTheNameSaysThem(
    name: String, foods: [String], note: String?
  ) throws {
    #expect(try saved(name, foods.map { try food($0) }).foodsNote == note)
  }

  @Test func leavesTheNoteOutOnlyWhereItRepeatsTheName() throws {
    var random = SeededGenerator(seed: 12)
    for _ in 0..<500 {
      let meal = anySaved(&random)
      let repeats = meal.name.lowercased() == meal.foodNames.lowercased()
      #expect(meal.foodsNote == (repeats ? nil : meal.foodNames))
      guard meal.foodNames.count <= Rules.longestSavedMealName else { continue }
      #expect(try meal.renamed(to: meal.foodNames).foodsNote == nil)
    }
  }

  @Test func keepsItsNameAsAFoodsNameIsKeptAndAddsUpItsFoods() throws {
    let meal = try saved("  Work lunch ", [food(calories: 200), food("Jam", calories: 50)])
    #expect(meal.name == "Work lunch")
    #expect(meal.energy.calories == 250)
    #expect(meal.lastUsed == at)
  }

  @Test(
    arguments: [
      ("", SavedMeal.Refusal.name(.noName)), ("  ", .name(.noName)),
      (String(repeating: "a", count: 61), .name(.nameTooLong)),
      ("Toa\u{202E}st", .name(.nameNotPlain)),
    ] as [(String, SavedMeal.Refusal)])
  func refusesANameThatCannotBeShownInARow(name: String, refusal: SavedMeal.Refusal) {
    #expect(throws: refusal) { try saved(name) }
    #expect(throws: refusal) { try saved().renamed(to: name) }
  }

  @Test func holdsOnlyWhatAMealCan() throws {
    #expect(throws: SavedMeal.Refusal.foods(.noFoods)) { try saved("a", []) }
    let many = try Array(repeating: food(), count: 31)
    #expect(throws: SavedMeal.Refusal.foods(.tooManyFoods)) { try saved("a", many) }
    let most = try MealFood(name: "Feast", energy: Energy.mostPerMeal)
    let heavy = [most, most]
    #expect(throws: SavedMeal.Refusal.foods(.tooMuchEnergy)) { try saved("a", heavy) }
    #expect(throws: SavedMeal.Refusal.foods(.noTime)) {
      try saved(used: Date(timeIntervalSince1970: .nan))
    }
  }

  /// One read back under looser limits can still be renamed.
  @Test func renamingChangesTheNameAlone() throws {
    let foods = try Array(repeating: food(), count: 31)
    let loose = try #require(SavedMeal.saved(id: UUID(), name: "Old", foods: foods, lastUsed: at))
    let renamed = try loose.renamed(to: " New ")
    #expect(renamed.name == "New")
    #expect((renamed.id, renamed.foods, renamed.lastUsed) == (loose.id, foods, at))
  }

  @Test(
    arguments: [
      (["Toast, white bread", "Banana"], "Toast and banana"),
      (["Porridge"], "Porridge"),
      (["Eggs", "BBQ sauce", "Bacon, grilled"], "Eggs, BBQ sauce and bacon"),
      (["Bread, white", "Bread, brown"], "Bread"),
      ([", odd"], ", odd"),
    ] as [([String], String)])
  func suggestsANameFromTheFoods(names: [String], suggested: String) throws {
    #expect(SavedMeal.suggestedName(for: try names.map { try food($0) }) == suggested)
  }

  @Test func theSuggestedNameIsAlwaysOneThatCanBeSaved() {
    #expect(
      checkProperty(cases: 2000) { random in
        let foods = (0..<Int.random(in: 1...30, using: &random)).compactMap { _ in
          try? MealFood(name: anyText(&random), energy: .zero)
        }
        guard !foods.isEmpty else { return true }
        let name = SavedMeal.suggestedName(for: foods)
        return (try? saved(name, foods))?.name == name
      })
  }

  @Test func isReadBackFromARecordUnchanged() {
    #expect(
      checkProperty { random in
        let meal = anySaved(&random)
        return SavedMealRecord(meal).savedMeal(id: meal.id) == meal
      })
  }

  @Test func aDamagedRecordIsNotRead() throws {
    let good = SavedMealRecord(try saved())
    let damaged: [(String?, Data?, Date?)] = [
      (nil, good.foods, at), (" ", good.foods, at), ("a", nil, at), ("a", Data("[]".utf8), at),
      ("a", Data("nonsense".utf8), at), ("a", good.foods, nil),
      ("a", good.foods, Date(timeIntervalSince1970: .infinity)),
      (String(repeating: "a", count: 5000), good.foods, at),
      ("a", Data(#"[{"name":"x","amount":"","kilojoules":-1}]"#.utf8), at),
    ]
    for (name, foods, used) in damaged {
      let record = SavedMealRecord(name: name, foods: foods, lastUsed: used)
      #expect(record.savedMeal(id: UUID()) == nil, "\(name ?? "none")")
    }
    #expect(good.savedMeal(id: UUID()) != nil)
  }

  @Test func theLatestUsedIsFirstWithOneOrderForTies() {
    #expect(
      checkProperty { random in
        let meals = (0..<Int.random(in: 0...12, using: &random)).map { _ in anySaved(&random) }
        let list = TrackerData(savedMeals: .success(meals)).savedMealList
        let order = list.all.map { (-$0.lastUsed.timeIntervalSince1970, $0.id.uuidString) }
        return zip(order, order.dropFirst()).allSatisfy(<)
          && list == TrackerData(savedMeals: .success(meals.shuffled(using: &random))).savedMealList
          && list.onPanel == Array(list.all.prefix(3))
          && list.seeAll == (meals.count > 3 ? meals.count : nil)
      })
  }

  @Test func saysHowManyCannotBeReadAndWhatIsKeptAlready() throws {
    let toast = try saved()
    let list = TrackerData(savedMeals: .success([toast]), unreadableSavedMeals: 2).savedMealList
    #expect(list.unreadable == 2)
    #expect(list.note == "2 of my meals can't be read. Nothing has been deleted.")
    #expect(
      TrackerData(unreadableSavedMeals: 1).savedMealList.note?.hasPrefix("1 of my meals ") == true)
    #expect(TrackerData().savedMealList.note == nil)
    #expect(list.keeping(toast.foods) == toast)
    #expect(try list.keeping([food(amount: "1 slice")]) == nil)
    #expect(try list.keeping([food(), food()]) == nil)
  }
}
