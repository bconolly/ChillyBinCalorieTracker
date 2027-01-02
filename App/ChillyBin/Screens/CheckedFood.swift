import SwiftUI
import Tracking
import UIKit

/// A photo that was just taken, with the ways on from the screen that shows what is got from it.
struct TakenPhoto {
  /// The bytes of the photo, which are not to be had once they have been used.
  let picture: Data
  /// Told when the bytes are no longer needed.
  let used: @MainActor () -> Void
  let retake: @MainActor () -> Void
  let typeIt: @MainActor () -> Void
}

extension HeldWords {
  /// Reads out `words`, or what was held, unless the lock covers the app, as they say what was
  /// read from a photo.
  @MainActor mutating func readOut(_ words: String?, behind lock: AppLockKeeper) {
    if let due = say(words, isCovered: lock.lock.isCovered) { announce(due) }
  }
}

/// Reads out `words` only where the lock does not cover the app now, for words that are out of
/// date by the time it is uncovered.
@MainActor func announce(_ words: String, unlessCoveredBy lock: AppLockKeeper) {
  var unkept = HeldWords()
  unkept.readOut(words, behind: lock)
}

/// A screen's tries at keeping the food that was checked on it.
@MainActor @Observable final class Submission {
  let saving = Saving()
  private(set) var refusal: String?

  /// What was said of the food as it was no longer stands.
  func clear() {
    refusal = nil
    saving.clear()
  }

  /// Keeps the food by `keep`, which gives why it was refused. `done` is called only once it is
  /// saved or listed.
  func submit(
    _ taker: FoodTaker, done: @escaping @MainActor () -> Void,
    keep: (FoodTaker, Saving) -> String?
  ) {
    saving.clear()
    refusal = keep(taker.after(done), saving)
  }

  /// The line above the button, where `problem` is what is wrong with the food now.
  func note(problem: String?, again button: String) -> String? {
    LabelResultScreen.note(
      problem: problem, refusal: refusal,
      failure: saving.failureWords("Your choices are", again: button))
  }
}

extension View {
  /// The foot of a screen of checked food: what is wrong, then the button that keeps it, which a
  /// problem turns off. `shown` is the food as it stands.
  func checkedFooter(
    _ taker: FoodTaker, _ submission: Submission, problem: String?, shown: some Equatable,
    addAnother: (@MainActor () -> Void)? = nil, save: @escaping @MainActor () -> Void
  ) -> some View {
    let note = submission.note(problem: problem, again: taker.saveTitle)
    return footer(
      taker.saveTitle, isEnabled: problem == nil, addAnother: addAnother, action: save,
      above: { if let note { PinnedNote(words: note) } }
    )
    .onChange(of: shown) { submission.clear() }
    // Refusals are read out where they are made.
    .onChange(of: note) { _, new in
      if let new, new != submission.refusal { announce(new) }
    }
    .disabled(submission.saving.isRunning)
    .heldWhile(submission.saving.isRunning)
  }
}

extension UIImage {
  /// A photo to show, cut to `crop` and no bigger than is needed, decoded away from the main
  /// thread. It is held in memory only.
  static func shown(
    _ data: Data, longestSide: Int, cropped crop: LabelCrop = .whole
  ) async -> UIImage? {
    await Task.detached(priority: .userInitiated) { () -> UIImage? in
      guard let whole = try? UprightPicture.decode(data, longestSide: longestSide) else {
        return nil
      }
      return UIImage(cgImage: UprightPicture.cut(whole, to: crop))
    }.value
  }
}
