import FamilySharing
import Foundation
import TestSupport
import Testing

@testable import Tracking

private let picture = Data([1, 2, 3])

private func seen(_ names: [String], count: Int = 1) -> [SeenFood] {
  names.map { SeenFood(name: $0, count: count) }
}

/// Read once for the suite, as reading it takes about a second.
@MainActor private let library = FoodLibrary()

@MainActor private func keeper(
  _ foods: [SeenFood], _ chooser: (any FoodChooser)?,
  limit: TimeLimit = TimeLimit(.seconds(3600))
) -> PhotoKeeper {
  PhotoKeeper(
    recogniser: ScriptedFoodRecogniser([foods]), library: library, chooser: chooser,
    limit: limit)
}

/// A keeper whose food list is already read, which takes longer than a held call is waited for.
@MainActor private func loaded(_ held: Held) async -> PhotoKeeper {
  let photo = keeper(seen(["pie", "cake"]), held, limit: held.limit)
  _ = await library.count()
  return photo
}

/// The names of the table's foods for names of the everyday list.
private func tableNames(_ names: [String]) -> [String] {
  names.compactMap { name in EverydayFoods.bundled.first { $0.name == name }?.foodName }
}

/// Answers each question, and waits out the limit, only when told to.
private struct Held: FoodChooser {
  let model = Gate<[String]>()
  let clock = Gate<Duration?>()
  let limits = Gate<Duration?>()

  var limit: TimeLimit {
    TimeLimit(Rules.foodChoiceLimit) { asked in
      #expect(asked == Rules.foodChoiceLimit)
      _ = try await clock.wait()
    }
  }

  func likeliest(of choices: [String], for name: String, in picture: Data) async throws -> [String]
  {
    try await model.wait()
  }

  func close() async {
    await model.close()
    await clock.close()
  }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct PhotoChoiceTests {
  @Test func theFirstChoiceIsShownAsTheFoodWithTheOthersBelow() async {
    let chooser = ScriptedFoodChooser([
      .success(["cheesecake", "meat pie", "apple pie", "quiche"])
    ])
    let photo = keeper(seen(["pie"], count: 2), chooser)
    await photo.read(picture)
    let row = photo.rows?.first
    #expect(row?.name == tableNames(["cheesecake"]).first)
    #expect(row?.seenName == "Pie")
    #expect(row?.otherChoices.map(\.name) == ["Meat pie", "Apple pie"])
    #expect(row?.otherChoices.map(\.food.name) == tableNames(["meat pie", "apple pie"]))
    #expect(photo.draft.problem == nil)
    let serve = EverydayFoods.bundled.first { $0.name == "cheesecake" }
    let food = row?.portion?.food
    #expect(
      row?.portion == food.map { Portion.first(of: $0, count: 2, serve: serve?.firstServe(of: $0)) }
    )
    #expect(await chooser.names == ["pie"])
    #expect(await chooser.offered == [FoodKinds.bundled[0].choices])
    #expect(await chooser.pictures == [picture])
  }

  /// The list's serve of carbonara is a plate of 350 g, which is not the table's usual one.
  @Test func aChoiceIsShownAndTakenInItsOwnServe() async throws {
    let photo = keeper(seen(["pasta"]), ScriptedFoodChooser([.success(["carbonara", "pad thai"])]))
    await photo.read(picture)
    let row = try #require(photo.rows?.first)
    #expect(row.portion?.amount == .grams(350))
    let food = try #require(row.portion?.food)
    #expect(food.usualServe.tenthsOfAGram != 3500)
    photo.draft.take(try #require(row.otherChoices.first), for: row.id)
    let other = try #require(photo.rows?.first)
    photo.draft.take(try #require(other.otherChoices.first), for: row.id)
    #expect(photo.rows?.first?.portion?.amount == .grams(350))
  }

  /// A plain "pie" is no food of its own, so it is left to the person.
  @Test(
    arguments: [
      nil, [], ["unicorn"], ["Cheesecake"], ["cheesecake "], ["soup"], ["pie"],
      Array(repeating: "unicorn", count: Rules.mostAnswerEntries) + ["cheesecake"],
    ] as [[String]?])
  func withNoUsableAnswerTheFirstAnswerStands(answer: [String]?) async {
    let chooser = ScriptedFoodChooser(answer.map { [.success($0)] } ?? [])
    for asked in [chooser, nil] as [ScriptedFoodChooser?] {
      let photo = keeper(seen(["pie"]), asked)
      await photo.read(picture)
      #expect(photo.draft.problem == .notInFoodList("Pie"))
      #expect(photo.rows?.first?.otherChoices == [])
    }
  }

  @Test func onlyThreeFoodsThatDifferAreKept() async {
    let answer = ["pad thai", "fried noodles", "carbonara", "carbonara", "lasagne", "ramen"]
    let photo = keeper(seen(["pasta"]), ScriptedFoodChooser([.success(answer)]))
    await photo.read(picture)
    #expect(photo.rows?.first?.name == tableNames(["pad thai"]).first)
    #expect(photo.rows?.first?.otherChoices.map(\.name) == ["Carbonara", "Lasagne"])
  }

  @Test func atMostTwoFoodsAreAskedAboutInTheOrderSeen() async {
    let chooser = ScriptedFoodChooser([.success(["quiche"]), .success(["banana bread"])])
    let photo = keeper(seen(["rice", "pie", "meat pie", "cake", "curry"]), chooser)
    await photo.read(picture)
    #expect(await chooser.names == ["pie", "cake"])
    let names = photo.rows?.map(\.name)
    #expect(names?[1] == tableNames(["quiche"])[0])
    #expect(names?[3] == tableNames(["banana bread"])[0])
    #expect(names?[4] == "Curry")
  }

  @Test(
    arguments: [
      TimedOut(), RecogniserUnavailable(), UnreadablePicture(), CancellationError(),
    ] as [any Error])
  func afterAFailureNothingMoreIsAsked(error: any Error) async {
    let chooser = ScriptedFoodChooser([.failure(error), .success(["banana bread"])])
    let photo = keeper(seen(["pie", "cake"]), chooser)
    await photo.read(picture)
    #expect(await chooser.names == ["pie"])
    #expect(photo.rows?.map(\.name) == ["Pie", "Cake"])
  }

  @Test func anAnswerBeforeTheLimitIsKeptAndNoneAfterIt() async throws {
    let held = Held()
    let photo = await loaded(held)
    let reading = Task { await photo.read(picture) }
    try await held.model.reached()
    await held.model.answer(.success(["quiche"]))
    try await held.model.reached(2)
    try await held.clock.reached()
    await held.clock.answer(.success(nil))
    await reading.value
    await held.model.answer(.success(["banana bread"]))
    #expect(photo.rows?.map(\.name) == [tableNames(["quiche"])[0], "Cake"])
    // One limit for all the questions of a photo.
    #expect(await held.clock.waits == 1)
    await held.close()
  }

  @Test func nothingIsAskedOnceThePhotoIsNoLongerWanted() async throws {
    let held = Held()
    let photo = await loaded(held)
    let reading = Task { await photo.read(picture) }
    try await held.model.reached()
    photo.draft.discard()
    await held.model.answer(.success(["quiche"]))
    // So that a question that should not be fails the test and does not hang it.
    await held.model.close()
    await reading.value
    #expect(await held.model.waits == 1)
    #expect(photo.draft.state == .discarded)
    await held.close()
  }

  @Test func aCancelledReadLeavesTheDraftAnalysing() async throws {
    let held = Held()
    let photo = await loaded(held)
    let reading = Task { await photo.read(picture) }
    try await held.model.reached()
    reading.cancel()
    await reading.value
    await held.model.answer(.success(["quiche"]))
    #expect(photo.draft.state == .analysing)
    await held.close()
  }
}

private let heard = ["pie", "cake", "pasta", "curry", "rice", "meat pie", "unicorn", "salad"]
private let offerable = FoodKinds.bundled.flatMap(\.choices)

private func anyReply(_ random: inout SeededGenerator) -> Result<[String], any Error> {
  if Int.random(in: 0..<5, using: &random) == 0 { return .failure(TimedOut()) }
  return .success(
    (0..<Int.random(in: 0...60, using: &random)).map { _ in
      Bool.random(using: &random) ? offerable.randomElement(using: &random)! : anyText(&random)
    })
}

@MainActor @Suite(.timeLimit(.minutes(5))) struct PhotoChoicePropertyTests {
  @Test func onlyOfferedNamesAreUsedAndNeverMoreThanTwoQuestionsAreAsked() async {
    let holds = await checkAsyncProperty { random in
      let names = (0..<Int.random(in: 1...6, using: &random)).map { _ in
        heard.randomElement(using: &random)!
      }
      let replies = [anyReply(&random), anyReply(&random), anyReply(&random)]
      let chooser = ScriptedFoodChooser(replies)
      let plain = PhotoKeeper(
        recogniser: ScriptedFoodRecogniser([seen(names)]), library: library)
      let photo = PhotoKeeper(
        recogniser: ScriptedFoodRecogniser([seen(names)]), library: library, chooser: chooser)
      await plain.read(picture)
      await photo.read(picture)
      let (asked, offered) = (await chooser.names, await chooser.offered)
      guard asked.count <= Rules.mostFoodsAskedAgain, let first = plain.rows,
        let rows = photo.rows, rows.count == first.count
      else { return false }
      return zip(rows, first).allSatisfy { row, before in
        let place = asked.firstIndex { $0.lowercased() == before.seenName.lowercased() }
        let said = place.flatMap { try? replies[$0].get() } ?? []
        let usable = tableNames(
          said.prefix(Rules.mostAnswerEntries).filter { offered[place!].contains($0) })
        guard let food = usable.first else {
          return row.portion == before.portion && row.otherChoices.isEmpty
        }
        return row.portion?.food.name == food && row.otherChoices.count <= 2
          && row.otherChoices.allSatisfy { usable.contains($0.food.name) }
      }
    }
    #expect(holds)
  }
}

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
  let photo = keeper(foods, chooser, limit: limit)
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
    let held = Held()
    let photo = keeper(listed(pasta, "pasta"), held, limit: held.limit)
    _ = await library.count()
    let reading = Task { await photo.read(picture) }
    try await held.model.reached()
    #expect(photo.rows == nil)
    await held.model.answer(.success([]))
    await reading.value
    #expect(photo.rows?.count == 4)
    await held.close()
  }
}

private let gatheredAmong =
  pasta + [
    "pasta", "plain pasta", "ham", "bread", "toast", "chicken", "curry", "rice", "lettuce", "pie",
    "cake", "dhal", "fish and chips", "fries", "sushi", "salmon nigiri",
  ]

@MainActor struct PhotoGatheredPropertyTests {
  @Test func withAChooserThatNeverAnswersTheMealIsAsIfNothingWereGathered() async {
    let holds = await checkAsyncProperty { random in
      let said = (0..<Int.random(in: 0...12, using: &random)).map { _ in
        Bool.random(using: &random)
          ? gatheredAmong.randomElement(using: &random)! : anyText(&random)
      }
      let menuName =
        ["sandwich", "curry", "pasta", "wrap", anyText(&random)].randomElement(using: &random)!
      return await shown(listed(said, menuName), ScriptedFoodChooser())
        == shown(listed(said, nil), ScriptedFoodChooser())
    }
    #expect(holds)
  }
}

/// The bare word of a kind listed beside its parts is the dish they make up, not a food more.
@MainActor struct PhotoBareKindTests {
  @Test(
    arguments: [
      ("sandwich", [("sandwich", 1), ("ham", 2), ("bread", 2)], "ham sandwich", 958, 927),
      ("curry", [("curry", 1), ("chicken", 1), ("rice", 1)], "chicken curry", 3419, 2247),
      (
        "pasta", [("pasta", 1), ("beef mince", 1), ("tomato sauce", 1)], "spaghetti bolognese",
        2376, 2765
      ),
    ] as [(String, [(String, Int)], String, Int, Int)])
  func isTheDishThePartsMakeUp(
    menuName: String, said: [(String, Int)], chosen: String, once: Int, asFirstSaid: Int
  ) async {
    let foods = said.map { SeenFood(name: $0.0, count: $0.1) }
    let listed = SeenFood.listed(foods, showsFoodOrDrink: true, menuName: menuName)
    let answered = keeper(listed, ScriptedFoodChooser([.success([chosen])]))
    await answered.read(picture)
    #expect(answered.total.kilojoules == once)
    let unanswered = keeper(listed, ScriptedFoodChooser())
    await unanswered.read(picture)
    #expect(unanswered.total.kilojoules == asFirstSaid)
    #expect(unanswered.rows?.count == said.count)
  }
}
