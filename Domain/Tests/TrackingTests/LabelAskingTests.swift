import FamilySharing
import Foundation
import TestSupport
import Testing
import Tracking

private let words = lines(["Crunchy oats", "Baked in Victoria"])

private struct Failed: Error {}

@MainActor private func read(
  _ looks: [Result<[LabelPiece], any Error>], _ answers: [Result<LabelAnswer, any Error>]
) async -> (keeper: LabelKeeper, reader: ScriptedLabelReader, asker: ScriptedLabelAsker) {
  let reader = ScriptedLabelReader(results: looks)
  let asker = ScriptedLabelAsker(answers)
  let keeper = LabelKeeper(reader: reader, asker: asker)
  await keeper.read(labelPhoto)
  return (keeper, reader, asker)
}

@MainActor @Suite struct LabelAskingTests {
  @Test func aSureReadingAsksNobody() async {
    let (keeper, reader, asker) = await read(
      [.success(sureLabel)], [.success(servingAnswer("999 kJ"))])
    #expect(keeper.proposal?.read == kilojoules(1050))
    #expect(keeper.proposal?.needsChecking == false)
    #expect(await reader.details == [.full])
    #expect(await asker.pictures.isEmpty)
  }

  @Test(arguments: [unsureLabel, unreadPanel, words])
  func proposesTheModelsFigureToBeCheckedWithWhatItWasShown(full: [LabelPiece]) async {
    let (keeper, reader, asker) = await read(
      [.success(full), .success(unreadPanel)], [.success(servingAnswer("636 kJ"))])
    #expect(keeper.proposal?.read == kilojoules(636))
    #expect(keeper.proposal?.needsChecking == true)
    #expect(keeper.proposal?.servingSize == LabelAmount(tenths: 300, unit: .grams))
    #expect(keeper.crop == LabelCrop.panel(of: unreadPanel))
    #expect(keeper.crop != .whole)
    #expect(await reader.details == [.full, .quick])
    #expect(await asker.crops == [LabelCrop.panel(of: unreadPanel)])
    #expect(await asker.pictures == [labelPhoto])
  }

  @Test func theModelAgreeingDoesNotTurnTheCheckOff() async {
    let (keeper, _, _) = await read(
      [.success(unsureLabel), .success(unreadPanel)], [.success(servingAnswer("900 kJ"))])
    #expect(keeper.proposal?.needsChecking == true)
  }

  /// A figure the phone found is a reason to ask, even where the smaller copy shows no words.
  @Test func asksAboutTheWholePictureWhereThePanelIsNotPlaced() async {
    let (keeper, _, asker) = await read(
      [.success(unsureLabel), .success(words)], [.success(servingAnswer("636 kJ"))])
    #expect(await asker.crops == [.whole])
    #expect(keeper.proposal?.read == kilojoules(636))
  }

  @Test(arguments: [["Energy"], ["Protein 5 g"], ["Nutrition"], ["250 Cal"]])
  func asksWhereTheSmallerCopyShowsAnySignOfAPanel(found: [String]) async {
    let (_, _, asker) = await read(
      [.success(words), .success(lines(found))], [.success(servingAnswer("636 kJ"))])
    #expect(await asker.crops == [.whole])
  }

  @Test(arguments: [[], words, lines(["Fatigue", "Deserve a buffet", "Served here"])])
  func asksNothingOfAPictureWithNoSignOfAPanel(found: [LabelPiece]) async {
    let (keeper, _, asker) = await read(
      [.success(words), .success(found)], [.success(servingAnswer("636 kJ"))])
    #expect(keeper.draft.state == .unavailable(.noEnergyFound))
    #expect(await asker.pictures.isEmpty)
  }

  @Test(
    arguments: [
      .success(LabelAnswer.nothing), .success(servingAnswer("9%")),
      .failure(RecogniserUnavailable()),
      .failure(UnreadablePicture()), .failure(Failed()), .failure(TimedOut()),
    ] as [Result<LabelAnswer, any Error>])
  func keepsThePhonesOwnReadingWhenTheModelGivesNothing(
    result: Result<LabelAnswer, any Error>
  ) async {
    let (keeper, _, asker) = await read([.success(unsureLabel), .success(unreadPanel)], [result])
    #expect(keeper.proposal?.read == kilojoules(900))
    #expect(keeper.proposal?.needsChecking == true)
    #expect(keeper.crop == LabelCrop(unsureLabel))
    #expect(await asker.pictures.count == 1)
  }

  @Test func saysItTookTooLongOnlyWhereTheModelRanOutOfTimeWithNothingElseFound() async {
    let late = await read([.success(unreadPanel), .success(unreadPanel)], [.failure(TimedOut())])
    #expect(late.keeper.draft.state == .unavailable(.tookTooLong))
    let none = await read([.success(unreadPanel), .success(unreadPanel)], [.success(.nothing)])
    #expect(none.keeper.draft.state == .unavailable(.noEnergyFound))
  }

  @Test(arguments: [TimedOut(), UnreadablePicture(), Failed()] as [any Error])
  func keepsThePhonesOwnReadingWhenTheSmallerCopyCannotBeRead(error: any Error) async {
    let (keeper, _, asker) = await read([.success(unsureLabel), .failure(error)], [])
    #expect(keeper.proposal?.read == kilojoules(900))
    #expect(await asker.pictures.isEmpty)
    let (empty, _, _) = await read([.success(unreadPanel), .failure(error)], [])
    #expect(empty.draft.state == .unavailable(.noEnergyFound))
  }

  @Test func stillAsksAfterAFullReadThatRanOutOfTime() async {
    let found = await read(
      [.failure(TimedOut()), .success(unreadPanel)], [.success(servingAnswer("636 kJ"))])
    #expect(found.keeper.proposal?.read == kilojoules(636))
    #expect(found.keeper.proposal?.needsChecking == true)
    for (look, result) in [
      (
        Result<[LabelPiece], any Error>.success(unreadPanel),
        Result<LabelAnswer, any Error>.success(.nothing)
      ),
      (.success(words), .success(servingAnswer("636 kJ"))),
      (.failure(TimedOut()), .success(servingAnswer("636 kJ"))),
    ] {
      let (keeper, _, _) = await read([.failure(TimedOut()), look], [result])
      #expect(keeper.draft.state == .unavailable(.tookTooLong))
    }
  }

  /// Where the smaller copy gives no place for the panel, or cannot be read.
  @Test(
    arguments: [
      .success(lines(["Crunchy oats"])), .success([]), .failure(TimedOut()), .failure(Failed()),
      .failure(CancellationError()),
    ] as [Result<[LabelPiece], any Error>])
  func cutsToThePanelOfTheFullReadWhereTheSmallerCopyGivesNone(
    quick: Result<[LabelPiece], any Error>
  ) async {
    let full = lines(["NUTRITION INFORMATION", "Per serve", "Energy 900 kJ"])
    let (keeper, _, asker) = await read(
      [.success(full), quick], [.success(servingAnswer("636 kJ"))])
    #expect(await asker.crops == [LabelCrop.panel(of: full)])
    #expect(LabelCrop.panel(of: full) != .whole)
    #expect(keeper.crop == LabelCrop.panel(of: full))
    #expect(keeper.proposal?.read == kilojoules(636))
  }

  @Test func aCancellationNobodyAskedForFromTheModelIsAFailureLikeAnyOther() async {
    let (keeper, _, _) = await read(
      [.success(unsureLabel), .success(unreadPanel)], [.failure(CancellationError())])
    #expect(keeper.proposal?.read == kilojoules(900))
    let (empty, _, _) = await read(
      [.success(unreadPanel), .success(unreadPanel)], [.failure(CancellationError())])
    #expect(empty.draft.state == .unavailable(.noEnergyFound))
  }

  @Test func aCancellationNobodyAskedForFromTheReaderNeverLeavesTheDraftAnalysing() async {
    let (full, _, _) = await read([.failure(CancellationError())], [])
    #expect(full.draft.state == .unavailable(.unreadablePicture))
    let (quick, _, _) = await read([.success(unsureLabel), .failure(CancellationError())], [])
    #expect(quick.proposal?.read == kilojoules(900))
  }

  @Test func aPictureThatCannotBeOpenedEndsThere() async {
    let (keeper, reader, asker) = await read([.failure(UnreadablePicture())], [])
    #expect(keeper.draft.state == .unavailable(.unreadablePicture))
    #expect(await reader.details == [.full])
    #expect(await asker.pictures.isEmpty)
  }
}
