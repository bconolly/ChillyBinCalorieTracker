import FamilySharing
import Foundation
import Observation

/// Finds the foods of a photo of a meal in the food list, for the screen that shows them.
@MainActor @Observable public final class PhotoKeeper: PictureKeeper {
  public var draft = PhotoMeal()
  var given: [PhotoMeal.Row]?
  private let recogniser: any FoodRecogniser
  /// Asked again about a food named only by its kind. Nil where there is none to ask.
  private let chooser: (any FoodChooser)?
  /// One for all the questions of a photo.
  private let limit: TimeLimit
  /// Also searched when a food is chosen by hand.
  public let library: FoodLibrary

  public init(
    recogniser: any FoodRecogniser, library: FoodLibrary, chooser: (any FoodChooser)? = nil,
    limit: TimeLimit = TimeLimit(Rules.foodChoiceLimit)
  ) {
    self.recogniser = recogniser
    self.library = library
    self.chooser = chooser
    self.limit = limit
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
    let attempt = draft.attempt
    await ask {
      let seen = SeenFoods(try await recogniser.foods(in: picture))
      // Without the food list there is nothing a food can be found in.
      guard let matched = await library.matched(seen) else { throw RecogniserUnavailable() }
      let asked = try await askedAgain(matched, in: picture, for: attempt)
      return await partsWhereUnchosen(asked)
    } found: { matched, attempt in
      draft.found(matched, for: attempt)
    }
  }

  private struct Question: Sendable {
    /// Of the food asked about, among those seen.
    let place: Int
    let name: String
    let offered: [String]
  }

  /// What was answered, kept where the limit that ends the asking cannot lose it.
  private actor Answers {
    private(set) var kept: [(question: Question, said: [String])] = []

    func keep(_ said: [String], to question: Question) {
      kept.append((question, Array(said.prefix(Rules.mostAnswerEntries))))
    }
  }

  /// The foods with the choices of those whose names say only a kind, as far as the chooser gave
  /// any in time. Whatever goes wrong in asking, the foods are returned. Only a cancelled read
  /// throws.
  private func askedAgain(
    _ foods: [MatchedFood], in picture: Data, for attempt: DraftAttempt
  ) async throws -> [MatchedFood] {
    let questions = questions(about: foods)
    guard let chooser, !questions.isEmpty else { return foods }
    let answers = Answers()
    do {
      try await limit.run {
        for question in questions {
          guard await self.draft.isAwaiting(attempt) else { return }
          do {
            let said = try await chooser.likeliest(
              of: question.offered, for: question.name, in: picture)
            // Too late once the limit has passed.
            try Task.checkCancellation()
            await answers.keep(said, to: question)
          } catch {
            return
          }
        }
      }
    } catch is TimedOut {
      // What was answered before it stands.
    }
    var asked = foods
    for (question, said) in await answers.kept {
      asked[question.place].choices = await library.choices(said, of: question.offered)
    }
    return asked
  }

  /// A kind gathered from its parts stands only where it was given choices. Otherwise the foods
  /// are as first listed, so that no part is lost, with the choices any other of them was given.
  private func partsWhereUnchosen(_ foods: [MatchedFood]) async -> [MatchedFood] {
    let unchosen = foods.first { !$0.seen.ungathered.isEmpty && $0.choices.isEmpty }
    guard let unchosen,
      let first = await library.matched(SeenFoods(unchosen.seen.ungathered))
    else { return foods }
    return first.map { food in
      var food = food
      food.choices = foods.first { $0.seen == food.seen }?.choices ?? []
      return food
    }
  }

  private func questions(about foods: [MatchedFood]) -> [Question] {
    let all = foods.enumerated().compactMap { place, matched in
      FoodKinds.choices(for: matched).map {
        Question(place: place, name: matched.seen.name, offered: $0)
      }
    }
    return Array(all.prefix(Rules.mostFoodsAskedAgain))
  }
}
