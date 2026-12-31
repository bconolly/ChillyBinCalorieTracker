import Foundation
import TestSupport
import Testing

@testable import Tracking

private let table = try! FoodTable.bundled().foods
private let search = FoodSearch(foods: table)

private func names(_ text: String) -> [String] { search.matches(text).map(\.name) }

private func food(_ id: String, _ name: String, serve: String = "1 piece") -> Food {
  Food(
    id: id, name: name, energyPer100g: .zero,
    serves: [FoodServe(label: serve, tenthsOfAGram: 1000)])
}

private func ordered(_ text: String, _ foods: [Food]) -> [String] {
  FoodSearch(foods: foods).matches(text).map(\.name)
}

/// The start of a few words of a food's name, so that random text often matches something. It
/// always holds a word, as blank text finds nothing whatever follows it.
private func typed(_ random: inout SeededGenerator) -> String {
  let name = table.randomElement(using: &random)!.name
  var words = name.split { !$0.isLetter && !$0.isNumber }.map(String.init)
  words.shuffle(using: &random)
  return words.prefix(.random(in: 1...3, using: &random))
    .map { String($0.prefix(.random(in: 1...$0.count, using: &random))) }
    .joined(separator: [" ", ", ", "-", ""].randomElement(using: &random)!)
}

/// Typed text of any length and any characters.
func anyText(_ random: inout SeededGenerator) -> String {
  let length = [0, 1, 5, 40, 2000].randomElement(using: &random)!
  var text = String.UnicodeScalarView()
  for _ in 0..<length {
    let limit: UInt32 = [0x80, 0x800, 0x1_0000, 0x11_0000].randomElement(using: &random)!
    text.append(Unicode.Scalar(.random(in: 0..<limit, using: &random)) ?? "a")
  }
  return String(text)
}

struct FoodSearchTests {
  @Test(arguments: [
    "toast white", "WHITE, Toast!", "  white   toast  ", "whi toa", "tóàst whïte", "ｔｏａｓｔ white",
  ])
  func ignoresCaseAccentsPunctuationAndWordOrder(text: String) {
    #expect(names(text).contains("Bread, white, toasted"))
  }

  @Test func everyTypedWordHasToStartAWord() {
    #expect(!names("oast").contains("Bread, white, toasted"))
    #expect(!names("toast zebra").contains("Bread, white, toasted"))
  }

  @Test(arguments: ["", "   ", ", - !", "'", "\u{301}"])
  func blankTextFindsNothing(text: String) {
    #expect(names(text).isEmpty)
  }

  @Test(arguments: [
    ("eggs", "Egg"), ("tomatoes", "Tomato"), ("peaches", "Peach"), ("berries", "berry"),
    ("radishes", "Radish"), ("bananas", "Banana"),
  ])
  func findsTheSingularForAPlural(plural: String, singular: String) {
    #expect(search.matches(plural).contains { $0.name.contains(singular) })
  }

  @Test(arguments: [("peas", "pea"), ("eggs", "egg"), ("cos", "co")])
  func aSingularWorkedOutFromTheTextHasToBeAWholeWord(text: String, singular: String) {
    let others = names(text).filter { name in
      !name.lowercased().split { !$0.isLetter }.contains {
        $0 == singular || $0.hasPrefix(text)
      }
    }
    #expect(others.isEmpty, "\(others.prefix(5))")
  }

  @Test func findsCosLettuceAndNoGarlicForGas() {
    #expect(names("cos").first == "Lettuce, cos, raw")
    #expect(names("gas").isEmpty)
  }

  @Test func readsAnApostropheAsPartOfItsWord() {
    let foods = [food("F1", "Cheese, goat's milk")]
    for text in ["goat", "goats", "goat's", "goat’s"] {
      #expect(ordered(text, foods).count == 1, "\(text)")
    }
  }

  @Test func ordersByHowLikelyTheFoodIsMeant() {
    let foods = [
      food("F1", "Cake, with egg"), food("F2", "Salad, egg"), food("F3", "Eggplant"),
      food("F4", "Egg white"), food("F5", "Egg, emu", serve: Food.fallbackServeLabel),
      food("F6", "Egg, hen"), food("F7", "Egg"),
    ]
    #expect(
      ordered("egg", foods) == [
        "Egg", "Egg, hen", "Egg, emu", "Egg white", "Eggplant", "Salad, egg", "Cake, with egg",
      ])
  }

  @Test(arguments: [
    ("milk", "Milk, cow, fluid"), ("egg", "Egg, chicken"), ("rice", "Rice, white"),
    ("tea", "Tea, black"), ("banana", "Banana, cavendish"), ("yoghurt", "Yoghurt, natural"),
    ("chicken breast", "Chicken, breast"), ("beer", "Beer"),
    ("coffee", "Coffee"),
  ])
  func putsAUsualFoodFirst(text: String, start: String) throws {
    let first = try #require(names(text).first)
    #expect(first.hasPrefix(start), "\(first)")
  }

  @Test func offersWhiteToastNearTheTop() {
    #expect(names("toast").prefix(5).contains("Bread, white, toasted"))
  }
}

struct FoodSearchPropertyTests {
  private static let slices = 16

  /// In slices, which run side by side.
  @Test(arguments: 0..<slices)
  func everyFoodIsFoundByItsOwnFullName(slice: Int) {
    let lost = stride(from: slice, to: table.count, by: Self.slices).map { table[$0] }
      .filter { food in !search.matches(food.name).contains(food) }
    #expect(lost.isEmpty, "\(lost.prefix(5).map(\.name))")
  }

  @Test func aFullNameIsFoundHoweverItIsWritten() {
    #expect(
      checkProperty { random in
        let food = table.randomElement(using: &random)!
        var words = food.name.split(separator: " ").map(String.init)
        words.shuffle(using: &random)
        var text = words.joined(separator: [" ", ", ", "  "].randomElement(using: &random)!)
        if Bool.random(using: &random) { text = text.uppercased() }
        return search.matches(text).contains(food)
      })
  }

  @Test func addingLettersNeverAddsMatches() {
    let letters = Array("abcdefghijklmnopqrstuvwxyzséé19 ,'’-\u{301}ß")
    #expect(
      checkProperty { random in
        var text = typed(&random)
        var found = Set(search.matches(text).map(\.id))
        for _ in 0..<3 {
          text.append(letters.randomElement(using: &random)!)
          let now = Set(search.matches(text).map(\.id))
          guard now.isSubset(of: found) else { return false }
          found = now
        }
        return true
      })
  }

  @Test func noTypedTextCrashesIt() {
    #expect(
      checkProperty { random in
        let text = anyText(&random)
        return search.matches(Bool.random(using: &random) ? text : typed(&random) + text).count
          <= table.count
      })
  }

  @Test func veryLongTextIsSearchedAsItsStart() {
    #expect(!names("toast" + String(repeating: " toast", count: 100_000)).isEmpty)
    #expect(names(String(repeating: "a", count: 1_000_000)).isEmpty)
  }
}

private func whole(_ text: String, _ names: [String]) -> [String] {
  FoodSearch(foods: names.map { food($0, $0) })
    .wholeMatches(Set(FoodSearch.words(text)).map(FoodSearch.Wanted.whole)).map(\.food.name)
}

struct WholeWordSearchTests {
  @Test func everySeenWordHasToBeAWholeWord() {
    #expect(whole("ham", ["Ham, leg", "Hamburger"]) == ["Ham, leg"])
    #expect(whole("toast", ["Bread, toasted"]) == [])
    #expect(whole("white rice", ["Rice, white", "Rice, brown"]) == ["Rice, white"])
    #expect(whole("  ", ["Rice"]) == [])
  }

  @Test(arguments: [
    ("egg", "Eggs benedict"), ("eggs", "Egg, raw"), ("strawberry", "Strawberries"),
    ("strawberries", "Strawberry"), ("tomato", "Tomatoes"), ("tomatoes", "Tomato"),
    ("peach", "Peaches"), ("glass", "Glasses"),
  ])
  func allowsSingularsAndPluralsEitherWay(seen: String, name: String) {
    #expect(whole(seen, [name]) == [name])
  }

  @Test func leavesOutWhatAFoodIsMadeWithOrWithout() {
    let names = [
      "Salad, green, no added dressing", "Coffee, without milk", "Rice, cooked with stock",
    ]
    #expect(whole("dressing", names) == [])
    #expect(whole("milk", names) == [])
    #expect(whole("stock", names) == [])
  }
}
