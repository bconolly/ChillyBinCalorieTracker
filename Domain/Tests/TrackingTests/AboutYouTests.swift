import TestSupport
import Testing

@testable import Tracking

struct AboutYouTests {
  /// A missed row must never be saved as a figure the person did not give.
  @Test func startsWithNothingChosen() {
    let draft = AboutYou()
    #expect(draft.age == nil)
    #expect(draft.centimetres == nil)
    #expect(draft.gender == nil)
    #expect(draft.weightPick.kilograms == nil)
    #expect(draft.weightPick.tenth == 0)
    #expect(draft.activity == nil)
    #expect(draft.profile == nil)
  }

  @Test func offersWhatTheRulesAllow() {
    #expect(AboutYou.ages == 18...120)
    #expect(AboutYou.heights == 90...250)
    #expect(AboutYou.weights == 25...350)
    #expect(AboutYou.heights.contains(Rules.heightWheelStart))
    #expect(AboutYou.weights.contains(Rules.weightWheelStart))
  }

  @Test func makesAProfileOnlyOnceEverythingIsChosen() throws {
    var draft = AboutYou()
    draft.centimetres = 172
    draft.gender = .female
    draft.weightPick.kilograms = 82
    draft.weightPick.tenth = 4
    #expect(draft.profile == nil)
    draft.activity = .mostlyOnFoot
    #expect(draft.profile == nil)
    draft.age = 18
    let profile = try #require(draft.profile)
    #expect(profile.age.years == 18)
    #expect(profile.height.centimetres == 172)
    #expect(profile.gender == .female)
    #expect(profile.weight.kilograms == 82.4)
    #expect(profile.activity == .mostlyOnFoot)
  }

  @Test func theHeaviestWeightHasNoTenthsAboveIt() {
    var draft = AboutYou()
    #expect(draft.weightPick.tenths == 0...9)
    draft.weightPick.kilograms = 349
    draft.weightPick.tenth = 7
    draft.weightPick.kilograms = 350
    #expect(draft.weightPick.tenths == 0...0)
    #expect(draft.weightPick.tenth == 0)
    #expect(draft.weightPick.weight?.kilograms == 350)
  }

  /// Whatever the wheels can show is a profile the rules accept.
  @Test func everyChoiceMakesAProfile() {
    #expect(
      checkProperty { random in
        var draft = AboutYou()
        draft.age = .random(in: AboutYou.ages, using: &random)
        draft.centimetres = .random(in: AboutYou.heights, using: &random)
        draft.gender = Gender.allCases.randomElement(using: &random)
        draft.activity = ActivityLevel.allCases.randomElement(using: &random)
        draft.weightPick.tenth = .random(in: 0...9, using: &random)
        draft.weightPick.kilograms = .random(in: AboutYou.weights, using: &random)
        guard let profile = draft.profile else { return false }
        return profile.weight.tenths == draft.weightPick.kilograms! * 10 + draft.weightPick.tenth
          && draft.weightPick.tenths.contains(draft.weightPick.tenth)
      })
  }

  @Test func showsHeightInWholeCentimetresAndWeightToATenth() {
    #expect(Height(centimetres: 172)?.text == "172 cm")
    #expect(Weight(kilograms: 82)?.text == "82 kg")
    #expect(Weight(kilograms: 82.4)?.text == "82.4 kg")
    #expect(Weight(kilograms: 82.04)?.text == "82 kg")
  }
}

struct ProfileRecordTests {
  /// Saved rows hold these words, so changing one would make saved details unreadable.
  @Test func theSavedWordsNeverChange() {
    #expect(Gender.allCases.map(\.rawValue) == ["male", "female", "preferNotToSay"])
    #expect(
      ActivityLevel.allCases.map(\.rawValue)
        == ["mostlySitting", "someWalkingAndStanding", "mostlyOnFoot", "heavyWorkOrVeryActive"])
  }

  @Test func whatIsSavedReadsBackTheSame() throws {
    #expect(
      try checkProperty { random in
        let saved = SavedProfile(profile: randomProfile(&random), weighedOn: randomDay(&random))
        return try ProfileRecord(saved).checked() == saved
      })
  }

  @Test(arguments: ["age", "height", "gender", "weight", "activity", "year", "month", "day"])
  func aValueThatFailsTheChecksIsRefused(field: String) throws {
    var record = ProfileRecord(
      SavedProfile(
        profile: try #require(AboutYouTests.complete().profile),
        weighedOn: try #require(LocalDay(year: 2027, month: 1, day: 2))))
    switch field {
    case "age": record.age = 17
    case "height": record.centimetres = .nan
    case "gender": record.gender = "other"
    case "weight": record.kilograms = 0
    case "activity": record.activity = ""
    case "year": record.year = 0
    case "month": record.month = 13
    default: record.day = 32
    }
    #expect(throws: StoreError.unreadableData) { try record.checked() }
  }
}

extension AboutYouTests {
  static func complete() -> AboutYou {
    var draft = AboutYou()
    draft.age = 18
    draft.centimetres = 172
    draft.gender = .male
    draft.weightPick.kilograms = 82
    draft.activity = .mostlySitting
    return draft
  }
}

struct SavedDetailsAsChoicesTests {
  @Test func areTheChoicesThatGaveThem() {
    #expect(
      checkProperty { random in
        let profile = randomPickedProfile(&random)
        return AboutYou(profile).profile == profile
      })
  }
}

struct EmptyWheelRowTests {
  @Test(
    arguments: [
      (nil, nil, true), (nil, 81, true), (80, nil, true), (80, 81, false),
    ] as [(Int?, Int?, Bool)])
  func isOfferedUnlessAFigureWasHeldFromTheStartAndStillIs(
    opening: Int?, now: Int?, isOffered: Bool
  ) {
    #expect(EmptyWheelRow(openedOn: opening).isOffered(for: now) == isOffered)
  }
}
