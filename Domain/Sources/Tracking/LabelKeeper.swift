import Foundation
import Observation

/// Reads the picture of a label into a draft, for the screen that shows it.
@MainActor @Observable public final class LabelKeeper: PictureKeeper {
  public var draft = MealDraft()
  /// Where in the picture the label is.
  public private(set) var crop = LabelCrop.whole
  var given: LabelProposal?
  private let reader: any LabelTextReader

  public init(reader: any LabelTextReader) {
    self.reader = reader
  }

  /// The food to show: the one proposed, or the one just given while its screen closes.
  public var proposal: LabelProposal? { shown }

  /// To be called once the food is saved or listed.
  public func finish() {
    give()
  }

  public func read(_ picture: Data) async {
    await ask {
      try await reader.read(picture)
    } found: { pieces, attempt in
      crop = LabelCrop(pieces)
      draft.found(LabelReading(pieces), for: attempt)
    }
  }
}
