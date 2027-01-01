import FamilySharing
import Testing
import Tracking

struct ModelFailureTests {
  @Test func aModelThatCannotBeAskedIsNotAvailable() {
    #expect(throws: RecogniserUnavailable.self) {
      try ModelFailure.cannotBeAsked.answer(declined: [SeenFood]())
    }
  }

  /// So that the screen offers a retake, as for a picture with nothing in it.
  @Test func aPictureTheModelWillNotAnswerHasNothingInIt() throws {
    #expect(try ModelFailure.declined.answer(declined: [SeenFood]()) == [])
    #expect(try ModelFailure.declined.answer(declined: "nothing") == "nothing")
  }

  @Test func aModelThatGaveUpTookTooLong() {
    #expect(throws: TimedOut.self) { try ModelFailure.tookTooLong.answer(declined: [SeenFood]()) }
  }
}
