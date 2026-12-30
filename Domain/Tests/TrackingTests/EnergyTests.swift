import TestSupport
import Testing

@testable import Tracking

struct SeededGeneratorTests {
  @Test func matchesTheSplitMix64ReferenceOutput() {
    var random = SeededGenerator(seed: 0)
    #expect(random.next() == 0xE220_A839_7B1D_CDAF)
    #expect(random.next() == 0x6E78_9E6A_A1B9_65F4)
  }

  @Test func aSeedReplaysItsCases() {
    var first: [UInt64] = []
    var again: [UInt64] = []
    #expect(checkProperty(seed: 7) { first.append($0.next()) == () })
    #expect(checkProperty(seed: 7) { again.append($0.next()) == () })
    #expect(first == again)
    #expect(first.count == 500)
  }

  @Test func stopsAtTheFirstFailingCase() {
    var cases = 0
    let held = checkProperty(seed: 1) { _ in
      cases += 1
      return cases < 3
    }
    #expect(!held)
    #expect(cases == 3)
  }
}

struct EnergyTests {
  @Test(arguments: [(90, true), (110, true), (89, false), (111, false)])
  func isWithinAPercentEitherSide(figure: Int, expected: Bool) {
    #expect(figure.isWithin(percent: 10, of: 100) == expected)
    // A total that stopped at the largest number must not crash.
    #expect(!Int.max.isWithin(percent: 10, of: figure))
  }

  @Test func convertsWithTheAustralianFactor() {
    #expect(Energy(calories: 250)?.kilojoules == 1046)
    #expect(Energy(kilojoules: 1046)?.calories == 250)
    // 12.552 kJ is stored to the nearest kJ, not cut off.
    #expect(Energy(calories: 3)?.kilojoules == 13)
    // 2.092 kJ is exactly half a Cal.
    #expect(Energy(kilojoules: 2)?.calories == 0)
    #expect(Energy(kilojoules: 3)?.calories == 1)
  }

  @Test func refusesNegativeAndUnrepresentableAmounts() {
    #expect(Energy(kilojoules: -1) == nil)
    #expect(Energy(calories: -1) == nil)
    #expect(Energy(calories: Int.max) == nil)
    #expect(Energy(kilojoules: Int.max)?.calories == 2_204_438_823_340_051_579)
  }

  @Test func showsWholeCalGroupedByCommas() {
    #expect(Energy.zero.figureText(in: .calories) == "0")
    #expect(Energy(calories: 999)?.figureText(in: .calories) == "999")
    #expect(Energy(calories: 1240)?.figureText(in: .calories) == "1,240")
    #expect(Energy(calories: 1_005_000)?.figureText(in: .calories) == "1,005,000")
  }

  @Test func addingNeverOverflows() throws {
    let most = try #require(Energy(kilojoules: Int.max))
    let one = try #require(Energy(kilojoules: 1))
    #expect((most + one).kilojoules == Int.max)
    #expect((one + most).kilojoules == Int.max)
  }

  @Test func wholeCalSurvivesTheRoundTrip() {
    #expect(
      checkProperty { random in
        let calories = Int.random(in: 0...1_000_000_000, using: &random)
        return Energy(calories: calories)?.calories == calories
      })
    #expect((0...Energy.mostPerMeal.calories).allSatisfy { Energy(calories: $0)?.calories == $0 })
  }
}

struct TypedEnergyTests {
  @Test(arguments: [
    ("250", 250), ("0", 0), (" 250 ", 250), ("0250", 250), ("1,250", 1250), ("1 250", 1250),
    ("1\u{A0}250", 1250), ("1\u{202F}250", 1250), ("20,000", 20_000), ("250\n", 250),
  ])
  func reads(text: String, calories: Int) {
    #expect(Energy(typed: text, in: .calories)?.calories == calories)
  }

  @Test(arguments: [
    "", " ", "-5", "+5", "250.5", "250.0", "1.250", "1,25", "12,50", "1,2500", "1250,000",
    ",250", "250,", "0,250", "1,,250", "1  250", "1,2,500", "1 2 500", "12 50", "1,000 000", "2e3",
    "0x10", "NaN",
    "inf", "250 Cal", "two", "\u{FF12}\u{FF15}\u{FF10}", "\u{662}\u{665}", "2\u{301}50",
    "20001", "99999999999999999999999999", "1,000,000,000,000,000,000,000",
  ])
  func refuses(text: String) {
    #expect(Energy(typed: text, in: .calories) == nil)
  }

  @Test func neverCrashesOnAnyText() {
    let likely = Array("0123456789012345678901234567890123456789,, .-+e\n\u{A0}")
    #expect(
      checkProperty { random in
        let length = Int.random(in: 0...60, using: &random)
        var text = ""
        for _ in 0..<length {
          if Int.random(in: 0..<10, using: &random) > 0 {
            text.append(likely.randomElement(using: &random)!)
          } else if let scalar = Unicode.Scalar(UInt32.random(in: 0...0x10FFFF, using: &random)) {
            text.unicodeScalars.append(scalar)
          }
        }
        guard let read = Energy(typed: text, in: .calories) else { return true }
        return (0...Energy.mostPerMeal.kilojoules).contains(read.kilojoules)
      })
  }

  @Test func readsBackWhatItShows() {
    #expect(
      checkProperty { random in
        let calories = Int.random(in: 0...Energy.mostPerMeal.calories, using: &random)
        let shown = Energy(calories: calories)!.figureText(in: .calories)
        return Energy(typed: shown, in: .calories)?.calories == calories
          && Energy(typed: String(calories), in: .calories)?.calories == calories
      })
  }
}

struct GroupedTextTests {
  @Test(arguments: [(0, "0"), (999, "999"), (3739, "3,739"), (1_000_000, "1,000,000")])
  func putsACommaBetweenThousands(figure: Int, text: String) {
    #expect(figure.groupedText == text)
  }
}
