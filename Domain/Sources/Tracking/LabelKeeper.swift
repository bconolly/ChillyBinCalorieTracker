import FamilySharing
import Foundation
import Observation

/// Reads the picture of a label into a draft, for the screen that shows it. The phone's own
/// reader goes first, and its model is asked only where that is not sure.
@MainActor @Observable public final class LabelKeeper: PictureKeeper {
  public var draft = MealDraft() {
    didSet {
      if draft.state == .discarded || draft.attempt != oldValue.attempt { letGo() }
      // Not for a discard, which would change the screen as it is being left.
      if draft.attempt != oldValue.attempt { foundPanel = false }
    }
  }
  /// Whether the photo in hand, looked at with `showsPanel`, is of a label, so that it is the
  /// label's screen that shows it.
  public private(set) var foundPanel = false
  /// Where in the picture the label is.
  public private(set) var crop = LabelCrop.whole
  var given: LabelProposal?
  private let reader: any LabelTextReader
  private let asker: any LabelAsker
  /// The smaller copy's words of a photo that shows a panel, until it is read. They are the
  /// person's own data, so they are only ever in memory, and no longer than they are of use.
  private var glance: (picture: Data, pieces: [LabelPiece])?
  /// Changes when a look still being taken is no longer to be kept.
  private var look = DraftAttempt()

  public init(reader: any LabelTextReader, asker: any LabelAsker) {
    self.reader = reader
    self.asker = asker
  }

  /// The food to show: the one proposed, or the one just given while its screen closes.
  public var proposal: LabelProposal? { shown }

  var holdsWhatWasRead: Bool { glance != nil }

  /// To be called once the food is saved or listed.
  public func finish() {
    give()
  }

  /// Whether a photo taken as one of food shows a nutrition panel, and so is to be read as a
  /// label. No where that cannot be told. What was read of one that does is kept for `read`.
  public func showsPanel(_ picture: Data) async throws -> Bool {
    letGo()
    foundPanel = false
    let mine = look
    do {
      let pieces = try await unlessCancelled {
        try await reader.read(picture, detail: .quick)
      }
      try Task.checkCancellation()
      let isShown = LabelCrop.showsPanel(pieces)
      if isShown && mine == look {
        glance = (picture, pieces)
        foundPanel = true
      }
      return isShown
    } catch let error as CancellationError {
      throw error
    } catch {
      return false
    }
  }

  public func read(_ picture: Data) async {
    if glance?.picture != picture { letGo() }
    let attempt = draft.attempt
    await ask {
      try await label(in: picture, for: attempt)
    } found: { label, attempt in
      crop = label.crop
      draft.found(label.reading, for: attempt)
    }
    if draft.state != .analysing { letGo() }
  }

  private func letGo() {
    glance = nil
    look = DraftAttempt()
  }

  /// What was read, and the part of the picture it was read from.
  private typealias Label = (reading: LabelReading, crop: LabelCrop)

  /// The phone's own reading where it is sure, else the model's where that offers a figure, else
  /// the phone's own after all. Throws `TimedOut` where time ran out with no figure to offer.
  private func label(in picture: Data, for attempt: DraftAttempt) async throws -> Label {
    var own: Label?
    var words: [LabelPiece] = []
    do {
      words = try await unlessCancelled { try await reader.read(picture, detail: .full) }
      own = (LabelReading(words), LabelCrop(words))
    } catch is TimedOut {
      // The smaller copy may still be read, and the model asked.
    }
    var isLate = false
    if own?.reading.offered?.needsChecking != false {
      try checkStillWanted(attempt)
      var answered: Label?
      do {
        answered = try await askModel(about: picture, fullWords: words, for: attempt)
      } catch let error as CancellationError {
        throw error
      } catch {
        isLate = error is TimedOut
      }
      try checkStillWanted(attempt)
      if let answered { return answered }
    }
    guard let own, own.reading.offered != nil || !isLate else { throw TimedOut() }
    return own
  }

  /// The model's reading of the panel, or nil where it is not asked or offers no figure.
  private func askModel(
    about picture: Data, fullWords: [LabelPiece], for attempt: DraftAttempt
  ) async throws -> Label? {
    let quick = try await quickWords(picture)
    try checkStillWanted(attempt)
    let words = quick ?? []
    // Small print can be lost from the smaller copy, so a sign in either read will do.
    guard LabelCrop.hintsAtPanel(words) || LabelCrop.hintsAtPanel(fullWords) else { return nil }
    var crop = LabelCrop.panel(of: words)
    if crop == .whole { crop = LabelCrop.panel(of: fullWords) }
    // With no look at the smaller copy and no place for the panel, the whole picture is not sent.
    guard quick != nil || crop != .whole else { return nil }
    let answer = try await unlessCancelled {
      try await asker.answer(for: picture, within: crop)
    }
    let reading = LabelReading(answer)
    return reading.offered == nil ? nil : (reading, crop)
  }

  /// The smaller copy's words, or nil where it cannot be read.
  private func quickWords(_ picture: Data) async throws -> [LabelPiece]? {
    if let glance, glance.picture == picture { return glance.pieces }
    do {
      return try await unlessCancelled { try await reader.read(picture, detail: .quick) }
    } catch let error as CancellationError {
      throw error
    } catch {
      return nil
    }
  }

  /// A cancellation that nobody asked for is a failure like any other, as taking it for one would
  /// leave the draft analysing for good.
  private func unlessCancelled<Value: Sendable>(
    _ work: () async throws -> Value
  ) async throws -> Value {
    do {
      return try await work()
    } catch is CancellationError where !Task.isCancelled {
      throw StrayCancellation()
    }
  }

  /// Stops a read that was cancelled, or whose draft waits no more, before anything further is
  /// asked or shown.
  private func checkStillWanted(_ attempt: DraftAttempt) throws {
    try Task.checkCancellation()
    guard draft.isAwaiting(attempt) else { throw CancellationError() }
  }
}

private struct StrayCancellation: Error {}
