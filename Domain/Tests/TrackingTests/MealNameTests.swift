import Foundation
import TestSupport
import Testing

@testable import Tracking

private let noon = FixedClock(
  now: Date(timeIntervalSince1970: 1_800_000_000), timeZone: TimeZone(identifier: "UTC")!)

private func entered(_ name: String) throws -> Meal {
  try Meal(name: name, energy: .zero, clock: noon, type: .lunch)
}

private let flags = ["eng", "sct", "wls"].map { region in
  var flag = String.UnicodeScalarView([Unicode.Scalar(0x1F3F4)!])
  for letter in ("gb" + region).unicodeScalars {
    flag.append(Unicode.Scalar(0xE0000 + letter.value)!)
  }
  flag.append(Unicode.Scalar(0xE007F)!)
  return String(flag)
}

struct MealNameTests {
  @Test(arguments: flags)
  func takesTheHomeNationFlags(flag: String) throws {
    #expect(try entered("Pie \(flag)").name == "Pie \(flag)")
    #expect(Meal.name(from: "Pie \(flag)") == "Pie \(flag)")
  }

  @Test(arguments: [
    // Persian, with the non-joiner inside a word.
    "\u{645}\u{6CC}\u{200C}\u{631}\u{648}\u{645}",
    // A Devanagari virama followed by each joiner.
    "\u{915}\u{94D}\u{200C}\u{937}", "\u{915}\u{94D}\u{200D}\u{937}",
    "\u{1F469}\u{1F3FD}\u{200D}\u{1F373}", "\u{2764}\u{FE0F}\u{200D}\u{1F525} wings",
    "Sushi \u{845B}\u{E0100}", "\u{D55C}\u{AE00}", "No. 1\u{FE0F}\u{20E3}", "\u{2764}\u{FE0E}",
    "\u{1820}\u{180B}",
  ])
  func takesNamesThatNeedInvisibleCharacters(name: String) throws {
    #expect(try entered(name).name == name)
    #expect(Meal.name(from: name) == name)
  }

  @Test(arguments: [
    "\u{3164}", "\u{2800}", "\u{115F}\u{1160}", "\u{FFA0} \u{2800}", "\u{200C}", "\u{FE0F}",
  ])
  func aNameOfOnlyBlankLookingCharactersIsNoName(name: String) {
    #expect(throws: Meal.Refusal.noName) { try entered(name) }
    #expect(Meal.name(from: name) == "")
  }

  /// Each would look the same as the plain name beside it.
  @Test(arguments: [
    "Toast\u{3164}", "To\u{2800}ast", "To\u{34F}ast", "To\u{200C}ast", "To\u{200D}ast",
    "Toast\u{FE0F}\u{FE0F}", "Toast \u{FE0F}", "To\u{17B4}ast", "To\u{180B}\u{180B}ast",
    "Toast\u{E0067}", "Toast\u{1F3F4}\u{E0067}\u{E0062}\u{E007F}",
    "\u{645}\u{200C}\u{200C}\u{631}", "Toast\u{FE0F}", "Toast\u{FE0E}", "Toast\u{FE00}",
    "Toast\u{E0100}", "Toast\u{180B}", "B1\u{FE0F}", "\u{845B}\u{FE0F}",
  ])
  func refusesInvisibleCharactersThatChangeNothingSeen(name: String) {
    #expect(throws: Meal.Refusal.nameNotPlain) { try entered(name) }
    let kept = Meal.name(from: name)
    #expect(throws: Never.self) { try entered(kept) }
    #expect(kept.unicodeScalars.count < name.unicodeScalars.count)
  }

  @Test(arguments: ["Toast\u{3164}", "\u{2800}", "To\u{200C}ast"])
  func aMealSavedEarlierIsStillRead(name: String) throws {
    let meal = Meal.savedWithoutType(
      id: UUID(), name: name, energy: .zero, day: noon.today, loggedAt: noon.now,
      timeZone: noon.timeZone)
    #expect(meal?.name == name)
  }

  @Test func aTextCutShortKeepsWhatItCan() {
    let persian = String(repeating: "a", count: 159) + "\u{645}\u{200C}\u{631}"
    #expect(Meal.name(from: persian) == String(repeating: "a", count: 159) + "\u{645}")
  }

  @Test func whatIsMadeFromAnyTextIsAlwaysAName() {
    let parts =
      [
        "a", " ", "1", "\n", "\u{645}", "\u{94D}", "\u{200C}", "\u{200D}", "\u{200B}",
        "\u{FE0F}", "\u{3164}", "\u{2800}", "\u{301}", "\u{1F3F4}", "\u{E0067}", "\u{E007F}",
        "\u{1F373}",
      ] + flags
    #expect(
      checkProperty(cases: 2000) { random in
        let text = (0..<Int.random(in: 0...12, using: &random)).map { _ in
          parts.randomElement(using: &random)!
        }.joined()
        let name = Meal.name(from: text)
        if name.isEmpty { return true }
        return try! Meal(name: name, energy: .zero, clock: noon, type: .lunch).name == name
          && Meal.name(from: name) == name
      })
  }
}

struct ShortNameTests {
  @Test func isHeldToAsManyScalarsAsItsLimitAllows() {
    // Five scalars to a character, and four allowed for each of the five characters.
    let marked = "e" + String(repeating: "\u{301}", count: 4)
    let name = Meal.name(from: String(repeating: marked, count: 10), longest: 5)
    #expect(name.count == 4 && name.unicodeScalars.count == 20)
    #expect(!Meal.cutName(from: name, longest: 5).isCut)
    #expect(Meal.cutName(from: name + marked, longest: 5).isCut)
  }
}
