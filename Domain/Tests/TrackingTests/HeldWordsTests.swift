import TestSupport
import Testing
import Tracking

struct HeldWordsTests {
  @Test func saysAtOnceWhatIsNotCovered() {
    var held = HeldWords()
    #expect(held.say("Read", isCovered: false) == "Read")
    #expect(held.say(nil, isCovered: false) == nil)
  }

  @Test func keepsWhatIsCoveredUntilItIsNot() {
    var held = HeldWords()
    #expect(held.say("Read", isCovered: true) == nil)
    #expect(held.say(nil, isCovered: true) == nil)
    #expect(held.say(nil, isCovered: false) == "Read")
    #expect(held.say(nil, isCovered: false) == nil)
  }

  @Test func saysNothingWhileCoveredAndTheLatestOnceAfter() {
    #expect(
      checkProperty { random in
        var held = HeldWords()
        var waiting: String?
        return (0..<20).allSatisfy { step in
          let words = Bool.random(using: &random) ? "\(step)" : nil
          let isCovered = Bool.random(using: &random)
          waiting = words ?? waiting
          let expected = isCovered ? nil : waiting
          if !isCovered { waiting = nil }
          return held.say(words, isCovered: isCovered) == expected
        }
      })
  }
}
