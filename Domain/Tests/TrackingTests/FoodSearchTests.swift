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

  @Test func readsAnApostropheAsPartOfItsWord() {
    let foods = [food("F1", "Cheese, goat's milk")]
    for text in ["goat", "goats", "goat's", "goat’s"] {
      #expect(ordered(text, foods).count == 1, "\(text)")
    }
  }

  @Test func ordersByHowLikelyTheFoodIsMeant() {
    let foods = [
      food("F1", "Cake, with egg"), food("F2", "Salad, egg"), food("F3", "Eggplant"),
      food("F4", "Egg white"), food("F5", "Egg, emu", serve: "100 g"), food("F6", "Egg, hen"),
      food("F7", "Egg"),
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

  @Test func showsWhatIsFirstForCommonWords() {
    let words = [
      "toast", "milk", "egg", "banana", "rice", "chicken breast", "tea", "coffee", "apple",
      "cheese", "beer", "chips", "pasta", "yoghurt",
    ]
    for word in words {
      print("first for \(word): \(names(word).prefix(5).joined(separator: " | "))")
    }
  }

  @Test func saysHowLongASearchTakes() {
    let texts = ["t", "toast", "chicken breast", "zzzz"]
    // The table is read and its words worked out on first use, which is not part of a search.
    _ = search.matches("a")
    let taken = ContinuousClock().measure {
      for text in texts { _ = search.matches(text) }
    }
    print("one search takes about \(taken / texts.count) in a test build")
  }
}

struct FoodSearchPropertyTests {
  @Test func everyFoodIsFoundByItsOwnFullName() {
    let lost = table.filter { food in !search.matches(food.name).contains(food) }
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
