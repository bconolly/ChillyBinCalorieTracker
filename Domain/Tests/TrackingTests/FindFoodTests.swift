import Foundation
import Synchronization
import TestSupport
import Testing

@testable import Tracking

private let slice = FoodServe(label: "1 slice", tenthsOfAGram: 270)
private let thick = FoodServe(label: "1 slice", tenthsOfAGram: 380)
private let bread = Food(
  id: "F1", name: "Bread, white, toasted", energyPer100g: Energy(kilojoules: 1241)!,
  serves: [slice, thick])

struct PortionDraftTests {
  @Test func startsAtOneOfTheUsualServe() throws {
    let draft = PortionDraft(bread)
    #expect(draft.choice == .serve(slice))
    #expect(try draft.portion() == Portion(of: bread, .serves(slice, count: 1)))
  }

  @Test func startsFromAPortionAsItIs() throws {
    let serves = PortionDraft(try Portion(of: bread, .serves(thick, count: 3)))
    #expect(serves.choice == .serve(thick) && serves.count == 3 && serves.grams == "")
    let weighed = PortionDraft(try Portion(of: bread, .grams(120)))
    #expect(weighed.choice == .grams && weighed.grams == "120" && weighed.count == 1)
  }

  @Test func givesBackThePortionItStartedFrom() {
    #expect(
      checkProperty { random in
        let amount: Portion.Amount =
          Bool.random(using: &random)
          ? .serves(
            [slice, thick].randomElement(using: &random)!,
            count: Int.random(in: Rules.serveCounts, using: &random))
          : .grams(Int.random(in: Rules.grams, using: &random))
        // A portion of more energy than a meal can have is never one to start from.
        guard let portion = try? Portion(of: bread, amount) else { return true }
        return (try? PortionDraft(portion).portion()) == portion
      })
  }

  @Test func followsTheServeTheCountAndTheGrams() throws {
    var draft = PortionDraft(bread)
    draft.count = 2
    #expect(try draft.portion().energy.kilojoules == 670)
    draft.choice = .serve(thick)
    #expect(try draft.portion().energy.kilojoules == 943)
    draft.choice = .grams
    draft.grams = "100"
    #expect(try draft.portion().energy.kilojoules == 1241)
  }

  @Test(arguments: [("", PortionDraft.Problem.noGrams), ("  ", .noGrams)])
  func saysWhenNoGramsAreTyped(text: String, problem: PortionDraft.Problem) {
    var draft = PortionDraft(bread)
    draft.choice = .grams
    draft.grams = text
    #expect(throws: problem) { try draft.portion() }
  }

  @Test(arguments: ["0", "1.5", "10001", "a"])
  func refusesGramsThatCannotBeUsed(text: String) {
    var draft = PortionDraft(bread)
    draft.choice = .grams
    draft.grams = text
    #expect(throws: PortionDraft.Problem.refused(.grams)) { try draft.portion() }
  }

  @Test func refusesMoreEnergyThanAMealCanHave() {
    var draft = PortionDraft(
      Food(
        id: "F2", name: "Oil", energyPer100g: Rules.mostEnergyPer100g,
        serves: [FoodServe(label: "1 drum", tenthsOfAGram: 100_000)]))
    draft.count = 99
    #expect(throws: PortionDraft.Problem.refused(.tooMuchEnergy)) { try draft.portion() }
  }

  /// Whatever is chosen, there is either a portion to save or a reason there is none.
  @Test func anyChoiceGivesAPortionOrAProblem() {
    #expect(
      checkProperty { random in
        var draft = PortionDraft(bread)
        draft.choice = [.serve(slice), .serve(thick), .grams].randomElement(using: &random)!
        draft.count = Int.random(in: Rules.serveCounts, using: &random)
        draft.grams =
          Bool.random(using: &random)
          ? anyText(&random) : String(Int.random(in: Rules.grams, using: &random))
        guard let portion = try? draft.portion() else { return draft.choice == .grams }
        return draft.choice != .grams
          || portion.tenthsOfAGram == Portion.grams(typed: draft.grams)! * 10
      })
  }

  @Test(arguments: [
    (FoodServe(label: "1 slice", tenthsOfAGram: 270), "1 slice, 27 g"),
    (FoodServe(label: "1 cob", tenthsOfAGram: 1064), "1 cob, 106.4 g"),
    (FoodServe(label: "a pinch", tenthsOfAGram: 3), "a pinch, 0.3 g"),
    (FoodServe(label: "100 g", tenthsOfAGram: 1000), "100 g"),
  ])
  func aServeReadsWithItsWeight(serve: FoodServe, text: String) {
    #expect(serve.text == text)
  }
}

struct TypedNameTests {
  @Test(arguments: [
    ("  zucchini slice ", "zucchini slice"), ("two\nlines", "two lines"), ("a\u{202E}b", "ab"),
    ("", ""), (" \n ", ""), ("\u{301}", ""),
  ])
  func takesWhatAMealCanFromTypedText(text: String, name: String) {
    #expect(Meal.name(from: text) == name)
  }

  @Test func cutsALongNameToTheLongestAllowed() {
    #expect(Meal.name(from: String(repeating: "a", count: 500)).count == Meal.longestName)
  }

  @Test func cutsAShortNameBuiltFromTooManyMarks() {
    // 100 characters, but 2,100 scalars.
    let text = String(repeating: "a" + String(repeating: "\u{301}", count: 20), count: 100)
    let name = Meal.name(from: text)
    #expect(!name.isEmpty)
    #expect(name.count < text.count)
    #expect((try? Meal.checked(name)) == name)
  }

  /// The result is always empty or a name a meal keeps as it is.
  @Test func isAlwaysEmptyOrAGoodName() {
    #expect(
      checkProperty { random in
        let text = String(
          repeating: anyText(&random), count: Int.random(in: 1...40, using: &random))
        let name = Meal.name(from: text)
        return name.isEmpty || (try? Meal.checked(name)) == name
      })
  }
}

private final class Reads: Sendable {
  private let count = Mutex(0)
  var total: Int { count.withLock { $0 } }
  func add() { count.withLock { $0 += 1 } }
}

@MainActor struct FoodLibraryTests {
  @Test func readsTheTableOnceAndAwayFromTheMainThread() async throws {
    let reads = Reads()
    let library = FoodLibrary { () throws in
      #expect(!Thread.isMainThread)
      reads.add()
      return try FoodTable.bundled()
    }
    async let first = library.matches("white toasted")
    async let second = library.matches("")
    let shown = try #require(await first).prefix(Rules.foodsShownAtOnce)
    #expect(shown.contains { $0.name == "Bread, white, toasted" })
    #expect(try #require(await second).isEmpty)
    #expect(reads.total == 1)
  }

  @Test func givesNothingWhenTheTableCannotBeRead() async {
    let library = FoodLibrary { () throws in throw FoodTable.Failure.missing }
    #expect(await library.matches("bread") == nil)
  }
}

@MainActor struct FoodCountTests {
  @Test func saysHowManyFoodsThereAre() async throws {
    let library = FoodLibrary()
    #expect(await library.count() == (try FoodTable.bundled().foods.count))
    let missing = FoodLibrary { () throws in throw FoodTable.Failure.missing }
    #expect(await missing.count() == nil)
  }
}
