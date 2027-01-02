import FamilySharing
import Foundation
import TestSupport
import Testing

@testable import Tracking

private let picture = Data([1, 2, 3])

/// Read once for the suite, as reading it takes about a second.
@MainActor private let library = FoodLibrary()

private let pasta = ["spaghetti", "beef mince", "tomato sauce", "cheese"]

private func listed(_ names: [String], _ menuName: String?) -> [SeenFood] {
  let foods = names.map { SeenFood(name: $0, count: 1) }
  return SeenFood.listed(foods, showsFoodOrDrink: true, menuName: menuName)
}

/// What the screen has of a photo once it is read, with `foods` as the recogniser gave them.
@MainActor private func shown(
  _ foods: [SeenFood], _ chooser: (any FoodChooser)?,
  limit: TimeLimit = TimeLimit(.seconds(3600))
) async -> [String] {
  let photo = PhotoKeeper(
    recogniser: ScriptedFoodRecogniser([foods]), library: library, chooser: chooser, limit: limit)
  await photo.read(picture)
  return (photo.rows ?? []).map { row in
    let choices = row.otherChoices.map(\.name).joined(separator: ",")
    return "\(row.seenName) = \(row.name), \(row.portion?.amountText ?? "?") [\(choices)]"
  }
}

/// Never answers, and stops when the limit ends the asking.
private struct Silent: FoodChooser {
  func likeliest(of choices: [String], for name: String, in picture: Data) async throws -> [String]
  {
    try await Task.sleep(for: .seconds(3600))
    return []
  }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct PhotoGatheredTests {
  /// No chooser, one that declines, one that names nothing offered, and each way it can fail.
  nonisolated private static let unanswered: [Result<[String], any Error>?] = [
    nil, .success([]), .success(["unicorn"]), .failure(TimedOut()),
    .failure(RecogniserUnavailable()), .failure(UnreadablePicture()), .failure(CancellationError()),
  ]

  @Test(arguments: unanswered)
  func withNoChoiceTheFoodsAreShownAsFirstSaid(answer: Result<[String], any Error>?) async {
    let chooser = answer.map { ScriptedFoodChooser([$0]) }
    let first = await shown(listed(pasta, nil), nil)
    #expect(first.count == 4)
    #expect(await shown(listed(pasta, "pasta"), chooser) == first)
  }

  @Test func theyAreShownAsFirstSaidWhenTheLimitPasses() async {
    _ = await library.count()
    let limit = TimeLimit(.milliseconds(20))
    let result = await shown(listed(pasta, "pasta"), Silent(), limit: limit)
    #expect(result == (await shown(listed(pasta, nil), nil)))
  }

  @Test func aGatheredFoodThirdInLineGivesWayToItsParts() async {
    let said = ["pie", "cake", "bread", "ham", "cheese"]
    let chooser = ScriptedFoodChooser([.success(["quiche"]), .success(["banana bread"])])
    let result = await shown(listed(said, "sandwich"), chooser)
    let same = ScriptedFoodChooser([.success(["quiche"]), .success(["banana bread"])])
    #expect(result == (await shown(listed(said, nil), same)))
    #expect(result.count == 5)
    #expect(await chooser.names == ["pie", "cake"])
  }

  @Test func aChosenKindStandsForItsParts() async {
    let result = await shown(
      listed(pasta, "pasta"), ScriptedFoodChooser([.success(["carbonara"])]))
    #expect(result.count == 1)
    #expect(result.first?.hasPrefix("Pasta = ") == true)
  }

  /// Putting the parts back must not push a food past the most that are read.
  @Test func noFoodOfTheFirstAnswerIsLostToTheLimit() async {
    let said = ["rice", "apple", "banana", "egg"] + pasta + ["milk", "tea"]
    let first = await shown(listed(said, nil), nil)
    #expect(first.count == Rules.mostFoodsSeen)
    #expect(await shown(listed(said, "pasta"), nil) == first)
  }

  @Test func nothingIsShownWhileTheKindIsStillBeingAskedAbout() async throws {
    let model = Gate<[String]>()
    let chooser = Held(model: model)
    let photo = PhotoKeeper(
      recogniser: ScriptedFoodRecogniser([listed(pasta, "pasta")]), library: library,
      chooser: chooser, limit: TimeLimit(.seconds(3600)))
    _ = await library.count()
    let reading = Task { await photo.read(picture) }
    try await model.reached()
    #expect(photo.rows == nil)
    await model.answer(.success([]))
    await reading.value
    #expect(photo.rows?.count == 4)
    await model.close()
  }
}

private struct Held: FoodChooser {
  let model: Gate<[String]>

  func likeliest(of choices: [String], for name: String, in picture: Data) async throws -> [String]
  {
    try await model.wait()
  }
}

private let heard =
  pasta + [
    "pasta", "plain pasta", "ham", "bread", "toast", "chicken", "curry", "rice", "lettuce", "pie",
    "cake", "dhal", "fish and chips", "fries", "sushi", "salmon nigiri",
  ]

@MainActor struct PhotoGatheredPropertyTests {
  @Test func withAChooserThatNeverAnswersTheMealIsAsIfNothingWereGathered() async {
    let holds = await checkAsyncProperty { random in
      let said = (0..<Int.random(in: 0...12, using: &random)).map { _ in
        Bool.random(using: &random)
          ? heard.randomElement(using: &random)! : anyText(&random)
      }
      let menuName =
        ["sandwich", "curry", "pasta", "wrap", anyText(&random)].randomElement(using: &random)!
      return await shown(listed(said, menuName), ScriptedFoodChooser())
        == shown(listed(said, nil), ScriptedFoodChooser())
    }
    #expect(holds)
  }
}
