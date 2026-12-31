import FamilySharing
import TestSupport
import Testing
import Tracking

/// Two columns that agree with each other, so that nothing has to be checked.
private let sound = LabelReading(
  table([
    ["Serving size: 60 g"], [nil, "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
  ]))
/// One column with one unit, which nothing on the label backs up.
private let unsure = LabelReading(lines(["Per serve", "Energy 1050 kJ"]))

private func proposed(_ reading: LabelReading = sound) -> MealDraft {
  var draft = MealDraft()
  draft.found(reading, for: draft.attempt)
  return draft
}

private func proposal(_ draft: MealDraft) throws -> LabelProposal {
  guard case .proposed(let proposal) = draft.state else {
    try #require(Bool(false), "not proposed: \(draft.state)")
    throw UnreadablePicture()
  }
  return proposal
}

/// The foods a builder is left with after the draft is given to it.
private func given(_ draft: inout MealDraft) throws -> [MealFood] {
  var builder = MealBuilder(clock: FixedClock(now: .now, timeZone: .gmt), logged: [])
  try draft.give { (food) throws(Meal.FoodsRefusal) in try builder.add(food) }
  return builder.foods
}

struct MealDraftTests {
  @Test func startsByAnalysingAndProposesWhatTheLabelSays() throws {
    var draft = MealDraft()
    #expect(draft.state == .analysing)
    #expect(try given(&draft).isEmpty)
    draft.found(sound, for: draft.attempt)
    let proposal = try proposal(draft)
    #expect(proposal.read == kilojoules(1050))
    #expect(proposal.basis == .serving)
    #expect(proposal.servingSize == LabelAmount(tenths: 600, unit: .grams))
    #expect(proposal.servingsText == "1")
    #expect(proposal.total == kilojoules(1050))
    #expect(!proposal.needsChecking)
    #expect(proposal.problem == nil)
  }

  @Test func givesOneFoodAndThenIsDone() throws {
    var draft = proposed()
    let food = try MealFood(name: "Packaged food", amount: "60 g", energy: kilojoules(1050))
    #expect(try given(&draft) == [food])
    #expect(draft.state == .given)
    #expect(try given(&draft).isEmpty)
    draft.discard()
    #expect(draft.state == .given)
  }

  @Test func staysProposedWhenTheMealCannotTakeTheFood() throws {
    var draft = proposed()
    #expect(throws: Meal.FoodsRefusal.tooManyFoods) {
      try draft.give { (_) throws(Meal.FoodsRefusal) in throw .tooManyFoods }
    }
    #expect(try proposal(draft).total == kilojoules(1050))
  }

  @Test func saysPer100AndMillilitresWhereThatIsWhatTheLabelGives() throws {
    var grams = proposed(LabelReading(lines(["Per 100 g", "Energy 1750 kJ (418 Cal)"])))
    #expect(try proposal(grams).basis == .per100)
    grams.confirm()
    #expect(try given(&grams).map(\.amount) == ["100 g"])
    var drink = proposed(LabelReading(lines(["Per 100 mL", "Energy 180 kJ (43 Cal)"])))
    drink.confirm()
    #expect(try given(&drink).map(\.amount) == ["100 mL"])
    var unsized = proposed(LabelReading(lines(["Per serve", "Energy 1050 kJ (251 Cal)"])))
    unsized.confirm()
    #expect(try given(&unsized).map(\.amount) == ["1 serve"])
  }

  @Test func anUncheckedNumberHasToBeConfirmed() throws {
    var draft = proposed(unsure)
    #expect(try proposal(draft).problem == .needsChecking)
    #expect(try given(&draft).isEmpty)
    draft.confirm()
    #expect(try proposal(draft).problem == nil)
    #expect(try given(&draft).map(\.energy) == [kilojoules(1050)])
  }

  @Test func aNumberOverTheLimitCannotBeConfirmed() throws {
    var draft = proposed(LabelReading(lines(["Per 100 g", "Energy 5000 kJ"])))
    draft.confirm()
    #expect(try proposal(draft).problem == .tooHigh)
    #expect(try given(&draft).isEmpty)
  }

  @Test func saysWhyThereIsNothingAndCanBeRetaken() throws {
    var draft = MealDraft()
    let first = draft.attempt
    draft.found(LabelReading([]), for: first)
    #expect(draft.state == .unavailable(.noEnergyFound))
    #expect(try given(&draft).isEmpty)
    draft.retake()
    #expect(draft.state == .analysing)
    #expect(draft.attempt != first)
    draft.failed(UnreadablePicture(), for: draft.attempt)
    #expect(draft.state == .unavailable(.unreadablePicture))
    draft.retake()
    draft.failed(TimedOut(), for: draft.attempt)
    #expect(draft.state == .unavailable(.tookTooLong))
  }

  @Test func anAnswerToAnEarlierAttemptChangesNothing() {
    var draft = MealDraft()
    let first = draft.attempt
    draft.failed(TimedOut(), for: first)
    draft.found(sound, for: first)
    #expect(draft.state == .unavailable(.tookTooLong))
    draft.retake()
    draft.found(sound, for: first)
    draft.failed(TimedOut(), for: first)
    #expect(draft.state == .analysing)
    draft.found(sound, for: MealDraft().attempt)
    #expect(draft.state == .analysing)
  }

  @Test func theNameFollowsTheNameRules() throws {
    var draft = proposed()
    draft.rename("  Muesli bar ")
    #expect(try given(&draft).map(\.name) == ["Muesli bar"])
    var blank = proposed()
    blank.rename("   ")
    #expect(try given(&blank).map(\.name) == ["Packaged food"])
    var hidden = proposed()
    hidden.rename("two\u{202E}ways")
    #expect(try proposal(hidden).problem == .food(.name(.nameNotPlain)))
    #expect(try given(&hidden).isEmpty)
  }
}
