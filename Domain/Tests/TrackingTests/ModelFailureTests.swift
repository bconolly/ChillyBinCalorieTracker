import FamilySharing
import Testing
import Tracking

struct ModelFailureTests {
  @Test func aModelThatCannotBeAskedIsNotAvailable() {
    #expect(throws: RecogniserUnavailable.self) { try ModelFailure.cannotBeAsked.answer() }
  }

  /// So that the screen offers a retake, as for a photo with no food in it.
  @Test func aPictureTheModelWillNotAnswerHasNoFood() throws {
    #expect(try ModelFailure.declined.answer() == [])
  }

  @Test func aModelThatGaveUpTookTooLong() {
    #expect(throws: TimedOut.self) { try ModelFailure.tookTooLong.answer() }
  }
}
