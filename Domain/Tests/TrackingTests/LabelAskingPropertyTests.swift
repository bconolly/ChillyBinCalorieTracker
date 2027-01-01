import FamilySharing
import Foundation
import TestSupport
import Testing
import Tracking

private typealias Look = Result<[LabelPiece], any Error>
private typealias Said = Result<LabelAnswer, any Error>

private let words = lines(["Crunchy oats"])

/// A figure that no piece of text above prints, so it can only be the model's.
private let modelsFigure = 636

private let looks: [Look] = [
  .success(sureLabel), .success(unsureLabel), .success(unreadPanel), .success(words), .success([]),
  .failure(TimedOut()), .failure(UnreadablePicture()), .failure(CancellationError()),
]

private let figure = Said.success(servingAnswer("\(modelsFigure) kJ"))

/// A figure comes up often, so that many cases end in one being proposed.
private let answers: [Said] = [
  figure, figure, figure, figure, .success(.nothing), .failure(TimedOut()),
  .failure(RecogniserUnavailable()), .failure(UnreadablePicture()), .failure(CancellationError()),
]

@MainActor @Suite struct LabelAskingPropertyTests {
  @Test func keepsTheCheckAndThePhonesOwnReadingWhateverHappens() async {
    var proposed = 0
    let holds = await checkAsyncProperty(cases: 2000) { random in
      let full = looks.randomElement(using: &random)!
      let quick = looks.randomElement(using: &random)!
      let said = answers.randomElement(using: &random)!
      let asker = ScriptedLabelAsker([said])
      let keeper = LabelKeeper(
        reader: ScriptedLabelReader(results: [full, quick]), asker: asker)
      await keeper.read(labelPhoto)
      // The same reading where the model cannot be asked.
      let alone = LabelKeeper(
        reader: ScriptedLabelReader(results: [full]), asker: ScriptedLabelAsker())
      await alone.read(labelPhoto)
      let asked = await !asker.pictures.isEmpty
      // Nobody cancels here, so not even a reader or model that says it was cancelled may leave
      // the draft waiting.
      if keeper.draft.state == .analysing { return false }
      if (try? full.get()).map({ LabelReading($0).offered?.needsChecking == false }) == true {
        return !asked && keeper.draft.state == alone.draft.state
      }
      if keeper.proposal?.read == kilojoules(modelsFigure) {
        proposed += 1
        let held = (try? keeper.draft.food()) == nil && keeper.proposal?.needsChecking == true
        keeper.draft.confirm()
        return asked && held && (try? keeper.draft.food()) != nil
      }
      // The one thing the model's failing changes is why there is no figure.
      let isLate =
        asked && alone.draft.state == .unavailable(.noEnergyFound)
        && said.isTimedOut
      // With nothing proposed there is no part of the picture to show.
      return isLate
        ? keeper.draft.state == .unavailable(.tookTooLong)
        : keeper.draft.state == alone.draft.state && keeper.crop == alone.crop
    }
    #expect(holds)
    #expect(proposed > 100)
  }
}

extension Result where Failure == any Error {
  fileprivate var isTimedOut: Bool {
    if case .failure(let error) = self { error is TimedOut } else { false }
  }
}
