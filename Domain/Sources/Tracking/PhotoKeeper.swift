import Foundation
import Observation

/// Finds the foods of a photo of a meal in the food list, for the screen that shows them.
@MainActor @Observable public final class PhotoKeeper: PictureKeeper {
  public var draft = PhotoMeal()
  var given: [PhotoMeal.Row]?
  private let recogniser: any FoodRecogniser
  /// Also searched when a food is chosen by hand.
  public let library: FoodLibrary

  public init(recogniser: any FoodRecogniser, library: FoodLibrary) {
    self.recogniser = recogniser
    self.library = library
  }

  /// Nil until there are foods to show.
  public var rows: [PhotoMeal.Row]? { shown }

  /// The energy of the foods shown that are in the list.
  public var total: Energy { PhotoMeal.total(of: shown ?? []) }

  /// To be called once the foods are saved or listed.
  public func finish() {
    give()
  }

  public func read(_ picture: Data) async {
    await ask {
      let seen = SeenFoods(try await recogniser.foods(in: picture))
      // Without the food list there is nothing a food can be found in.
      guard let matched = await library.matched(seen) else { throw RecogniserUnavailable() }
      return matched
    } found: { matched, attempt in
      draft.found(matched, for: attempt)
    }
  }
}
