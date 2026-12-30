import Foundation
import Testing
import Tracking

@testable import ChillyBin

private final class TestClock: Tracking.Clock {
  var now = Date(timeIntervalSince1970: 1_800_000_000)
  let timeZone = TimeZone(identifier: "Australia/Sydney")!
}

/// Holds meals, or refuses what it is told to.
private actor TestStore: TrackerStore {
  private var meals: [Meal] = []
  var refusal: StoreError?

  func refuse(with refusal: StoreError?) {
    self.refusal = refusal
  }

  func read() throws(StoreError) -> TrackerData {
    if let refusal { throw refusal }
    return TrackerData(meals: meals)
  }

  func commit(_ changes: [TrackerChange]) throws(StoreError) {
    if let refusal { throw refusal }
    for case .addMeal(let meal) in changes { meals.append(meal) }
  }
}

private func toast(_ clock: TestClock) throws -> Meal {
  let energy = try #require(Energy(calories: 250))
  return try Meal(name: "Toast", energy: energy, clock: clock)
}

@MainActor private func meals(_ model: TodayModel) -> [String]? {
  guard case .ready(let summary) = model.state else { return nil }
  return summary.meals.map(\.name)
}

@MainActor @Suite struct TodayModelTests {
  @Test func opensTheStoreOnlyWhenAskedAndCanTryAgain() async {
    let store = TestStore()
    var opens = 0
    let model = TodayModel(clock: TestClock()) { () throws(StoreError) in
      opens += 1
      if opens == 1 { throw .cannotOpen }
      return store
    }
    #expect(opens == 0)
    #expect(model.state == .loading)
    await model.refresh()
    #expect(model.state == .failed)
    await model.refresh()
    #expect(meals(model) == [])
    await model.refresh()
    #expect(opens == 2)
  }

  @Test func saysWhenWhatIsSavedCannotBeRead() async {
    let store = TestStore()
    await store.refuse(with: .unreadableData)
    let model = TodayModel(clock: TestClock()) { store }
    await model.refresh()
    #expect(model.state == .failed)
  }

  @Test func showsASavedMealAndLeavesTodayAsItWasWhenASaveFails() async throws {
    let clock = TestClock()
    let store = TestStore()
    let model = TodayModel(clock: clock) { store }
    try await model.save(toast(clock))
    #expect(meals(model) == ["Toast"])
    await store.refuse(with: .cannotSave)
    await #expect(throws: StoreError.cannotSave) { try await model.save(toast(clock)) }
    #expect(meals(model) == ["Toast"])
  }

  @Test func movesToTheNewDayOnTheNextRead() async throws {
    let clock = TestClock()
    let store = TestStore()
    let model = TodayModel(clock: clock) { store }
    try await model.save(toast(clock))
    clock.now += 86_400
    await model.refresh()
    #expect(meals(model) == [])
  }
}
