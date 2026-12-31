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

/// The foods a builder is left with after the draft's food is added to it and the draft finished.
/// None while the draft has no food to give.
private func given(_ draft: inout MealDraft) throws -> [MealFood] {
  var builder = MealBuilder(clock: FixedClock(now: .now, timeZone: .gmt), logged: [])
  guard let food = try? draft.food() else { return [] }
  try builder.add(food)
  draft.finish()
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

  @Test func aSaveThatFailsLeavesTheDraftToBeTriedAgain() throws {
    var draft = proposed(unsure)
    draft.rename("Bar")
    draft.step(1)
    try draft.correct("1100", in: .kilojoules)
    let before = draft.state
    // Got, and then the save fails, so that the draft is never finished.
    let food = try draft.food()
    #expect(draft.state == before)
    #expect(try draft.food() == food)
    #expect(try given(&draft) == [food])
  }

  @Test func givesNoFoodAndCannotFinishUntilItCan() {
    var draft = MealDraft()
    #expect(throws: MealDraft.Refusal.notProposed) { try draft.food() }
    draft.finish()
    #expect(draft.state == .analysing)
    draft = proposed(unsure)
    let before = draft.state
    #expect(throws: MealDraft.Refusal.problem(.needsChecking)) { try draft.food() }
    draft.finish()
    #expect(draft.state == before)
  }

  @Test func aCancelledReadCanBeStartedAgain() {
    var draft = MealDraft()
    let attempt = draft.attempt
    draft.failed(CancellationError(), for: attempt)
    #expect(draft.state == .analysing)
    #expect(draft.attempt == attempt)
    draft.found(sound, for: attempt)
    #expect(Kind(draft.state) == .proposed)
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

  @Test func servingsChangeInHalvesWithinTheLimits() throws {
    var draft = proposed()
    #expect(try proposal(draft).canLower && proposal(draft).canRaise)
    draft.step(1)
    let one = try proposal(draft)
    #expect(one.servingsText == "1.5")
    #expect(one.total == kilojoules(1575))
    #expect(one.total.calories == 376)
    draft.step(-9)
    #expect(try proposal(draft).servingsText == "0.5")
    #expect(try !proposal(draft).canLower)
    draft.step(.max)
    #expect(try proposal(draft).servingsText == "99")
    #expect(try !proposal(draft).canRaise)
    draft.step(.min)
    draft.step(2)
    #expect(try given(&draft).map(\.amount) == ["1.5 × 60 g"])
  }

  @Test func aTotalPastTheMostForAMealCannotBeAdded() throws {
    var draft = proposed()
    draft.step(.max)
    #expect(try proposal(draft).problem == .food(.tooMuchEnergy))
    #expect(try given(&draft).isEmpty)
  }

  @Test func theReadNumberCanBeCorrectedInEitherUnit() throws {
    var draft = proposed(unsure)
    try draft.correct("1,100", in: .kilojoules)
    #expect(try proposal(draft).read == kilojoules(1100))
    #expect(try proposal(draft).problem == nil)
    try draft.correct("251", in: .calories)
    #expect(try proposal(draft).read == Energy(calories: 251))
  }

  @Test func aFigureLeftAsShownKeepsWhatWasRead() throws {
    var draft = proposed(LabelReading(lines(["Per serve", "Energy 1052 kJ"])))
    try draft.correct("251", in: .calories)
    #expect(try proposal(draft).read == kilojoules(1052))
    #expect(try !proposal(draft).needsChecking)
  }

  @Test(arguments: [
    ("", LabelProposal.CorrectionRefusal.figure(.missing)), ("  ", .figure(.missing)),
    ("about 5", .figure(.notAllowed)), ("-1", .figure(.notAllowed)), ("3701", .tooHigh),
    ("999999", .figure(.notAllowed)),
  ])
  func aCorrectionOutOfRangeIsRefused(typed: String, refusal: LabelProposal.CorrectionRefusal)
    throws
  {
    var draft = proposed(LabelReading(lines(["Per 100 g", "Energy 1750 kJ"])))
    let before = draft.state
    #expect(throws: refusal) { try draft.correct(typed, in: .kilojoules) }
    #expect(draft.state == before)
    try draft.correct("3700", in: .kilojoules)
    #expect(try proposal(draft).problem == nil)
  }
}

/// Anything that can happen to a draft. An answer is for the latest attempt or an earlier one.
private enum Event: CaseIterable {
  case found, foundNothing, failed, cancelled, retake, discard, confirm, rename, step, correct,
    save,
    finish
}

private struct Run {
  var draft = MealDraft()
  private var earlier = [MealDraft().attempt]
  private(set) var foods: [MealFood] = []

  mutating func apply(_ event: Event, _ random: inout SeededGenerator) throws {
    let asked = draft.attempt
    let stale = earlier.randomElement(using: &random)!
    let attempt = Int.random(in: 0..<4, using: &random) == 0 ? stale : asked
    switch event {
    case .found: draft.found(Bool.random(using: &random) ? sound : unsure, for: attempt)
    case .foundNothing: draft.found(LabelReading([]), for: attempt)
    case .failed: draft.failed(TimedOut(), for: attempt)
    case .cancelled: draft.failed(CancellationError(), for: attempt)
    case .retake: draft.retake()
    case .discard: draft.discard()
    case .confirm: draft.confirm()
    case .rename: draft.rename(["", "Bar", "a\nb"].randomElement(using: &random)!)
    case .step: draft.step(.random(in: -300...300, using: &random))
    case .correct:
      let typed = String(Int.random(in: 0...99_999, using: &random))
      try? draft.correct(typed, in: EnergyUnit.allCases.randomElement(using: &random)!)
    case .save: foods += try given(&draft)
    case .finish: draft.finish()
    }
    if draft.attempt != asked { earlier.append(asked) }
  }
}

/// Whether the draft is proposed with nothing wrong, the one time it has a food.
private func isReady(_ state: MealDraft.State) -> Bool {
  guard case .proposed(let proposal) = state else { return false }
  return proposal.problem == nil
}

private enum Kind: Equatable {
  case analysing, proposed, unavailable, discarded, given

  init(_ state: MealDraft.State) {
    self =
      switch state {
      case .analysing: .analysing
      case .proposed: .proposed
      case .unavailable: .unavailable
      case .discarded: .discarded
      case .given: .given
      }
  }
}

/// The state table: what each event can lead to, apart from leaving the draft as it is.
private func moves(from state: Kind, on event: Event) -> Kind? {
  switch (state, event) {
  case (.analysing, .found): .proposed
  case (.analysing, .foundNothing), (.analysing, .failed): .unavailable
  case (.proposed, .confirm), (.proposed, .rename), (.proposed, .step), (.proposed, .correct):
    .proposed
  case (.proposed, .save), (.proposed, .finish): .given
  case (.unavailable, .retake): .analysing
  case (.analysing, .discard), (.proposed, .discard), (.unavailable, .discard),
    (.discarded, .discard):
    .discarded
  default: nil
  }
}

struct MealDraftPropertyTests {
  @Test func onlyListedMovesArePossibleAndOnlyTheEndGivesAFood() throws {
    let holds = try checkProperty { random in
      var run = Run()
      for _ in 0..<30 {
        let before = run.draft.state
        let attempt = run.draft.attempt
        let event = Event.allCases.randomElement(using: &random)!
        try run.apply(event, &random)
        let after = run.draft.state
        guard after == before || Kind(after) == moves(from: Kind(before), on: event),
          run.draft.attempt == attempt || event == .retake,
          after != .given || before == .given || isReady(before),
          ((try? run.draft.food()) != nil) == isReady(after),
          run.foods.count <= (after == .given ? 1 : 0)
        else { return false }
      }
      return true
    }
    #expect(holds)
  }

  @Test func nothingChangesADiscardedDraft() throws {
    let holds = try checkProperty { random in
      var run = Run()
      for _ in 0..<Int.random(in: 0..<6, using: &random) {
        try run.apply(Event.allCases.randomElement(using: &random)!, &random)
      }
      run.draft.discard()
      let before = (run.draft.state, run.draft.attempt, run.foods)
      for _ in 0..<20 {
        try run.apply(Event.allCases.randomElement(using: &random)!, &random)
      }
      return (run.draft.state, run.draft.attempt, run.foods) == before
    }
    #expect(holds)
  }

  @Test func nothingChangesAFinishedDraft() throws {
    let holds = try checkProperty { random in
      var run = Run()
      run.draft = proposed()
      run.draft.step(.random(in: -5...5, using: &random))
      try run.apply(.save, &random)
      let before = (run.draft.state, run.draft.attempt, run.foods)
      for _ in 0..<20 {
        try run.apply(Event.allCases.randomElement(using: &random)!, &random)
      }
      return before.0 == .given && (run.draft.state, run.draft.attempt, run.foods) == before
    }
    #expect(holds)
  }

  @Test func theTotalIsServingsTimesTheReadNumberRoundedOnce() throws {
    let holds = try checkProperty { random in
      var draft = proposed()
      let read = Int.random(in: 0...Energy.mostPerMeal.kilojoules, using: &random)
      try draft.correct(String(read), in: .kilojoules)
      let halves = Int.random(in: 1...Rules.serveCounts.upperBound * 2, using: &random)
      // Two halves, one serving, to start with.
      draft.step(halves - 2)
      // Halves of a kJ, rounded up where one is left over.
      let exact = read * halves
      return try proposal(draft).total == kilojoules(exact / 2 + exact % 2)
    }
    #expect(holds)
  }

  @Test func anUncheckedNumberIsNeverUsed() throws {
    let holds = try checkProperty { random in
      var draft = proposed(unsure)
      for _ in 0..<20 {
        switch Int.random(in: 0..<3, using: &random) {
        case 0: draft.rename(["", "Bar"].randomElement(using: &random)!)
        case 1: draft.step(.random(in: -5...5, using: &random))
        default: try? draft.correct("not a figure", in: .calories)
        }
        guard try given(&draft).isEmpty, try proposal(draft).problem == .needsChecking else {
          return false
        }
      }
      return true
    }
    #expect(holds)
  }
}

struct CorrectedNumberTests {
  @Test func isNoLongerAsReadFromTheLabel() throws {
    var draft = proposed(unsure)
    #expect(try !proposal(draft).isCorrected)
    draft.confirm()
    #expect(try !proposal(draft).isCorrected)
    // The figure as it was read, typed again.
    try draft.correct("1050", in: .kilojoules)
    #expect(try !proposal(draft).isCorrected)
    try draft.correct("1100", in: .kilojoules)
    #expect(try proposal(draft).isCorrected)
    // Still not the label's, though nothing changes this time.
    try draft.correct("1100", in: .kilojoules)
    #expect(try proposal(draft).isCorrected)
  }

  @Test func aRefusedNumberLeavesItAsRead() throws {
    var draft = proposed(unsure)
    #expect(throws: LabelProposal.CorrectionRefusal.self) {
      try draft.correct("x", in: .kilojoules)
    }
    #expect(try !proposal(draft).isCorrected)
  }
}
