import Foundation
import TestSupport
import Testing
import Tracking

private let meal = Data("meal".utf8)
private let blurred = Data("blurred".utf8)

/// Reads each of the three pictures the same way every time: a panel with no energy figure, a
/// meal with no words, and one that cannot be read.
private struct SamePictureSameWords: LabelTextReader {
  func read(_ picture: Data, detail: LabelTextDetail) async throws -> [LabelPiece] {
    guard picture != blurred else { throw UnreadablePicture() }
    return picture == labelPhoto ? unreadPanel : []
  }
}

/// Whether the photo in hand was found to be of a label, which says which screen shows it.
@MainActor struct LabelFoundPanelTests {
  private let keeper = keeperWithNoModel(SamePictureSameWords())

  @Test(arguments: [(labelPhoto, true), (meal, false), (blurred, false)])
  func aPhotoIsFoundToBeOfALabelWhereItShowsAPanel(photo: Data, isLabel: Bool) async throws {
    #expect(!keeper.foundPanel)
    #expect(try await keeper.showsPanel(photo) == isLabel)
    #expect(keeper.foundPanel == isLabel)
  }

  /// So that the label's screen stays while it is read, and while it is left to type the food.
  @Test func itStaysFoundThroughTheReadAndADiscard() async throws {
    _ = try await keeper.showsPanel(labelPhoto)
    await keeper.read(labelPhoto)
    #expect(keeper.foundPanel)
    keeper.draft.discard()
    #expect(keeper.foundPanel)
  }

  @Test func aRetakeIsNotYetFoundToBeALabel() async throws {
    _ = try await keeper.showsPanel(labelPhoto)
    await keeper.read(labelPhoto)
    keeper.draft.retake()
    #expect(!keeper.foundPanel)
  }

  @Test func aLaterLookReplacesWhatWasFound() async throws {
    _ = try await keeper.showsPanel(labelPhoto)
    _ = try await keeper.showsPanel(meal)
    #expect(!keeper.foundPanel)
  }

  @Test func anyStepsLeaveItAsTheLastLookOfTheAttemptFoundIt() async throws {
    let holds = try await checkAsyncProperty { random in
      let keeper = keeperWithNoModel(SamePictureSameWords())
      var expected = false
      for _ in 0..<Int.random(in: 1...12, using: &random) {
        let photo = [labelPhoto, meal, blurred].randomElement(using: &random)!
        switch Int.random(in: 0..<4, using: &random) {
        case 0:
          expected = try await keeper.showsPanel(photo)
          if expected != (photo == labelPhoto) { return false }
        case 1: await keeper.read(photo)
        case 2:
          let attempt = keeper.draft.attempt
          keeper.draft.retake()
          if keeper.draft.attempt != attempt { expected = false }
        default: keeper.draft.discard()
        }
        if keeper.foundPanel != expected { return false }
      }
      return true
    }
    #expect(holds)
  }
}
