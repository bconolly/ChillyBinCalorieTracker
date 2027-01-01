import Foundation
import TestSupport
import Testing
import Tracking

struct LabelTextReaderTests {
  @Test func theScriptedReaderGivesEachAnswerInTurn() async throws {
    let line = LabelPiece("Energy", left: 0, top: 0, width: 1, height: 0.1)
    let reader = ScriptedLabelReader([[line], []])
    let first = try await reader.read(Data([1]))
    #expect(first.map(\.text) == ["Energy"])
    #expect(try await reader.read(Data([2])).isEmpty)
    await #expect(throws: UnreadablePicture.self) { try await reader.read(Data([3])) }
    #expect(await reader.pictures == [Data([1]), Data([2]), Data([3])])
  }

  @Test func theScriptedReaderSaysHowCloselyItWasAskedToLook() async throws {
    let reader = ScriptedLabelReader([[], []])
    _ = try await reader.read(Data([1]))
    _ = try await reader.read(Data([1]), detail: .quick)
    #expect(await reader.details == [.full, .quick])
  }

  @Test func aQuickLookIsAtASmallerCopy() {
    #expect(LabelTextDetail.full.longestSide == Rules.longestPictureSide)
    #expect(LabelTextDetail.quick.longestSide == 1024)
  }

  @Test func aLabelIsGivenFiveSeconds() {
    #expect(Rules.labelReadingLimit == .seconds(5))
  }

  @Test func smallPrintIsLookedForAndAPhoneCameraPhotoIsKeptWhole() {
    // Print on a photo of a whole packet, and the long side of a 12 megapixel photo.
    #expect(Rules.smallestLabelText < 1 / 60)
    #expect(Rules.longestPictureSide >= 4032)
  }
}
