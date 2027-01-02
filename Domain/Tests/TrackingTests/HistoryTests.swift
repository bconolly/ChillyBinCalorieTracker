import Foundation
import TestSupport
import Testing

@testable import Tracking

private let today = day("02/01/2027")

private func meal(_ date: String, _ calories: Int, at seconds: Double = 0) -> Meal {
  try! Meal(
    id: UUID(), name: "Soup", energy: Energy(calories: calories)!, day: day(date),
    loggedAt: Date(timeIntervalSince1970: seconds), type: .lunch)
}

private func history(
  _ meals: [Meal] = [], unreadable: [String?] = [], target: Int? = nil,
  unit: EnergyUnit = .calories
) -> History {
  let goal: Goal =
    target.map {
      let plan = try! GoalPlan(
        start: Weight(kilograms: 80)!, goal: Weight(kilograms: 70)!, target: Energy(calories: $0)!)
      return .active(plan, quarters: 0)
    } ?? .notSet
  return TrackerData(
    meals: meals, goal: .success(goal), unit: .success(unit),
    unreadableMeals: unreadable.map { $0.map(day) }
  ).history(on: today)
}

private let weekBefore = [
  "01/01/2027", "31/12/2026", "30/12/2026", "29/12/2026", "28/12/2026", "27/12/2026",
  "26/12/2026",
]

struct HistoryTests {
  @Test func listsTheSevenDaysBeforeTodayEvenWithNothingLogged() {
    let list = history()
    #expect(list.days.map(\.day.text) == weekBefore)
    #expect(list.days.allSatisfy { $0.note == "Nothing logged" && $0.totalText == nil })
    #expect(list.days.allSatisfy { $0.spokenTotal == nil })
    #expect(list.days.first?.title == "Friday 01/01/2027")
  }

  @Test func listsEveryOtherDayWithAMealNewestFirstAndNeverToday() {
    let list = history([
      meal("02/01/2027", 500), meal("15/11/2026", 300), meal("01/01/2027", 900, at: 2),
      meal("01/01/2027", 1040, at: 1), meal("03/01/2027", 100),
    ])
    #expect(list.days.map(\.day.text) == ["03/01/2027"] + weekBefore + ["15/11/2026"])
    let friday = list.days[1]
    #expect(friday.mealCount == 2 && friday.note == "2 meals")
    #expect(friday.total == Energy(calories: 900)! + Energy(calories: 1040)!)
    #expect(friday.totalText == "1,940 Cal" && friday.spokenTotal == "1,940 calories")
    #expect(list.days.last?.note == "1 meal")
  }

  @Test func groupsTheDaysShownByMonth() {
    let list = history([meal("01/12/2026", 300), meal("15/11/2026", 300)])
    let months = list.months(first: 100)
    #expect(months.map(\.name) == ["January 2027", "December 2026", "November 2026"])
    #expect(months.map(\.days.count) == [1, 7, 1])
    #expect(months.flatMap(\.days) == list.days)
    // Cut by days, not months.
    #expect(list.months(first: 3).map(\.days.count) == [1, 2])
    #expect(list.hasMore(than: 8) && !list.hasMore(than: 9))
    #expect(list.months(first: 0) == [])
    #expect(Rules.historyDaysShownAtOnce == 31)
  }

  @Test func saysATotalMayBeShortOnlyForTheDayOfADatedUnreadableMeal() {
    let list = history(
      [meal("01/01/2027", 900), meal("31/12/2026", 500)],
      unreadable: ["01/01/2027", "30/12/2026", "10/10/2026", "02/01/2027"])
    #expect(list.days.map(\.day.text) == weekBefore + ["10/10/2026"])
    #expect(list.days[0].totalText == "At least 900 Cal" && list.days[0].note == "1 meal")
    #expect(list.days[0].spokenTotal == "at least 900 calories")
    #expect(list.days[1].totalText == "500 Cal" && !list.days[1].isMissingMeals)
    #expect(list.days[2].note == "Can't be read")
    #expect(list.days[2].totalText == "At least 0 Cal")
    #expect(list.days[3].note == "Nothing logged")
  }

  @Test func anUnreadableMealWithNoDateMakesEveryTotalAtLeast() {
    let list = history([meal("01/01/2027", 900), meal("10/10/2026", 5)], unreadable: [nil])
    let totals = list.days.compactMap(\.totalText)
    #expect(totals == ["At least 900 Cal", "At least 5 Cal"])
    #expect(list.average.figureText == "At least 900")
    #expect(list.days[1].note == "Nothing logged")
  }

  @Test func saysOnceWhyTotalsAreShortWhereAListedDayIsMissingMeals() {
    let note = "2 saved meals can't be read. Nothing has been deleted."
    #expect(history(unreadable: ["01/01/2027", "02/01/2027"]).unreadableNote == note)
    let one = "1 saved meal can't be read. Nothing has been deleted."
    #expect(history(unreadable: [nil]).unreadableNote == one)
    // Today's total is not shown here, so a meal of today alone is not spoken of.
    #expect(history(unreadable: ["02/01/2027"]).unreadableNote == nil)
    #expect(history([meal("01/01/2027", 900)]).unreadableNote == nil)
  }

  @Test func anotherDaySpeaksOfUnreadableMealsOnlyWhereItMayBeMissingOne() {
    let data = TrackerData(unreadableMeals: [day("02/01/2027")])
    let note = "1 saved meal can't be read. Nothing has been deleted."
    #expect(data.summary(on: today).notesForAnotherDay == [note])
    #expect(data.summary(on: day("01/01/2027")).notesForAnotherDay == [])
    #expect(data.summary(on: day("01/01/2027")).notes == [note])
    let undated = TrackerData(unreadableMeals: [nil])
    #expect(undated.summary(on: day("01/01/2027")).notesForAnotherDay == [note])
  }

  @Test func averagesTheLoggedDaysOfTheSevenBeforeToday() {
    let list = history(
      [
        meal("02/01/2027", 9000), meal("01/01/2027", 1000), meal("01/01/2027", 940),
        meal("26/12/2026", 1800), meal("25/12/2026", 9000),
      ], target: 2000)
    let average = list.average
    #expect(average.heading == "Last 7 days")
    #expect(average.daysLogged == 2)
    #expect(average.figureText == "1,870")
    #expect(average.words == "Cal a day on average")
    #expect(average.note == "2 days logged. Target 2,000 Cal.")
    #expect(
      average.spoken
        == "Last 7 days, 1,870 calories a day on average. 2 days logged. Target 2,000 calories.")
  }

  @Test func namesNoTargetWhereThereIsNone() {
    let average = history([meal("01/01/2027", 700)]).average
    #expect(average.note == "1 day logged")
    #expect(average.spoken == "Last 7 days, 700 calories a day on average. 1 day logged")
  }

  @Test func saysSoWhereNothingIsLoggedInThoseDays() {
    let average = history([meal("02/01/2027", 500), meal("01/12/2026", 500)]).average
    #expect(average.average == nil && average.figureText == nil && average.daysLogged == 0)
    #expect(average.words == "Nothing logged in the last 7 days" && average.note == nil)
    #expect(average.spoken == "Nothing logged in the last 7 days")
    #expect(history(target: 2000).average.note == "Target 2,000 Cal.")
    let lost = history(unreadable: ["01/01/2027"]).average
    #expect(lost.words == "No meal of the last 7 days can be read" && lost.average == nil)
  }

  /// 16,003 kJ over two days is 1,912.4 Cal. Rounding the kJ first would make it 1,913.
  @Test(arguments: [
    (EnergyUnit.calories, [8001, 8002], "1,912"), (.kilojoules, [1, 2], "2"),
    (.calories, [8368, 8372], "2,000"), (.kilojoules, [10, 10, 11], "10"),
  ])
  func theAverageIsRoundedOnce(unit: EnergyUnit, kilojoules: [Int], text: String) {
    let meals = zip(weekBefore, kilojoules).map { date, amount in
      try! Meal(
        id: UUID(), name: "Soup", energy: Energy(kilojoules: amount)!, day: day(date),
        loggedAt: .distantPast, type: .lunch)
    }
    #expect(history(meals, unit: unit).average.figureText == text)
  }

  @Test func theFirstDaysOfAllListNeitherTodayNorADayTwice() {
    let first = day("01/01/0001")
    #expect(TrackerData().history(on: first).days.isEmpty)
    #expect(TrackerData().history(on: day("03/01/0001")).days.count == 2)
  }

  @Test func staysQuickWithSeveralYearsOfMeals() {
    let meals = (1...6000).map { index in
      try! Meal(
        id: UUID(), name: "Soup", energy: Energy(kilojoules: 1000)!,
        day: today.adding(days: -(index / 4 + 1)), loggedAt: Date(timeIntervalSince1970: 0),
        type: .lunch)
    }
    let data = TrackerData(meals: meals)
    let clock = ContinuousClock()
    // Compared with a pass over the meals for every day, so that a fast machine cannot hide one.
    // The best of three, so that a busy one cannot fail one pass.
    let onePass = (1...3).map { _ in clock.measure { _ = data.history(on: today) } }.min()!
    let days = data.history(on: today).days.map(\.day)
    let aPassADay = clock.measure { for day in days { _ = data.summary(on: day) } }
    #expect(onePass * 5 < aPassADay)
  }
}

private func anyData(_ random: inout SeededGenerator) -> (TrackerData, [Meal]) {
  let meals = (0..<Int.random(in: 0...40, using: &random)).map { index in
    let date = today.adding(days: Int.random(in: -60...3, using: &random))
    return meal(date.text, Int.random(in: 0...3000, using: &random), at: Double(index))
  }
  let unreadable = (0..<Int.random(in: 0...3, using: &random)).map { _ -> LocalDay? in
    Int.random(in: 0..<4, using: &random) == 0
      ? nil : today.adding(days: Int.random(in: -60...3, using: &random))
  }
  let unit = EnergyUnit.allCases.randomElement(using: &random)!
  return (TrackerData(meals: meals, unit: .success(unit), unreadableMeals: unreadable), meals)
}

struct HistoryPropertyTests {
  @Test func everyMealOfAnotherDayIsCountedInExactlyOneDay() {
    #expect(
      checkProperty { random in
        let (data, meals) = anyData(&random)
        let list = data.history(on: today)
        let others = meals.filter { $0.day != today }
        let dates = list.days.map(\.day)
        let shown = Int.random(in: 0...80, using: &random)
        return dates == Set(dates).sorted(by: >) && !dates.contains(today)
          && list.days.map(\.mealCount).reduce(0, +) == others.count
          && list.days.allSatisfy { listed in
            let its = others.filter { $0.day == listed.day }
            return listed.mealCount == its.count && listed.total == its.total(on: listed.day)
          }
          && list.days.map(\.total).reduce(.zero, +) == others.map(\.energy).reduce(.zero, +)
          && list.months(first: shown).flatMap(\.days) == Array(list.days.prefix(shown))
      })
  }

  @Test func unreadableMealsAreSpokenOfExactlyWhereATotalShownMayBeShort() {
    #expect(
      checkProperty { random in
        let (data, _) = anyData(&random)
        let list = data.history(on: today)
        let isShort = list.days.contains { $0.isMissingMeals }
        return (list.unreadableNote != nil) == isShort
          && list.days.allSatisfy { listed in
            let summary = data.summary(on: listed.day)
            return summary.notesForAnotherDay.isEmpty != summary.isMissingMeals
          }
      })
  }

  @Test func theAverageLiesBetweenTheLowestAndHighestLoggedDay() {
    #expect(
      checkProperty { random in
        let (data, _) = anyData(&random)
        let list = data.history(on: today)
        let week = weekBefore.map(day)
        let logged = list.days.filter { week.contains($0.day) && $0.mealCount > 0 }
        let figures = logged.map { $0.total.figure(in: data.shownUnit) }
        guard let average = list.average.average else { return figures.isEmpty }
        return list.average.daysLogged == figures.count
          && (figures.min()!...figures.max()!).contains(average.figure(in: data.shownUnit))
      })
  }
}
