import Foundation
import Observation

/// Reads the picture of a label into a draft, for the screen that shows it.
@MainActor @Observable public final class LabelKeeper {
  public var draft = MealDraft()
  /// Where in the picture the label is.
  public private(set) var crop = LabelCrop.whole
  private var given: LabelProposal?
  private let reader: any LabelTextReader

  public init(reader: any LabelTextReader) {
    self.reader = reader
  }

  /// The food to show: the one proposed, or the one just given while its screen closes.
  public var proposal: LabelProposal? {
    if case .proposed(let proposal) = draft.state { proposal } else { given }
  }

  /// Does nothing unless the draft is waiting for a picture to be read, so that what was changed
  /// is kept.
  public func read(_ picture: Data) async {
    guard draft.state == .analysing else { return }
    let attempt = draft.attempt
    do {
      let pieces = try await reader.read(picture)
      // An answer the draft no longer waits for says nothing of what is shown.
      guard draft.state == .analysing, draft.attempt == attempt else { return }
      crop = LabelCrop(pieces)
      draft.found(LabelReading(pieces), for: attempt)
    } catch {
      draft.failed(error, for: attempt)
    }
  }

  /// To be called once the food is saved or listed, as `MealDraft.finish`.
  public func finish() {
    let last = proposal
    draft.finish()
    if draft.state == .given { given = last }
  }
}
