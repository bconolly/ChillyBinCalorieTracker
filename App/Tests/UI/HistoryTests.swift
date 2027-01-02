import XCTest

/// Earlier days, which the app is asked to leave in a store of its own: two meals yesterday, one
/// the day before and one on each of a month of days some weeks back. Every value is made up.
final class HistoryTests: XCTestCase {
  @MainActor
  func testAnEarlierDayIsOpenedAndAMealOfItDeleted() throws {
    continueAfterFailure = false
    let app = launch()
    openHistory(app)
    assertShown(["Last 7 days, 725 calories a day on average. 2 days logged"], in: app)
    XCTAssertTrue(dayRow("Nothing logged", in: app).exists)
    let yesterday = dayRow("2 meals, 830 calories", in: app)
    assertTouchSize(yesterday.frame.height)
    try saveProof("s12-history")

    yesterday.tap()
    assertShown(["Total, 830 calories"], in: app)
    assertMeal("Chicken sandwich, 560 calories", in: app)
    try saveProof("s12-day")
    mealRows("Chicken sandwich, 560 calories", in: app).firstMatch.tap()
    let delete = app.buttons["Delete meal"]
    XCTAssertTrue(delete.waitForExistence(timeout: 10))
    delete.tap()
    app.alerts["Delete this meal?"].buttons["Delete"].tap()
    assertShown(["Total, 270 calories"], in: app)

    goBack(app)
    assertShown(["Last 7 days, 445 calories a day on average. 2 days logged"], in: app)
    XCTAssertTrue(dayRow("1 meal, 270 calories", in: app).exists)
    let more = app.buttons["Show more"]
    for _ in 0..<15 where !more.isHittable {
      app.swipeUp()
    }
    more.tap()
    XCTAssertTrue(more.waitForNonExistence(timeout: 10))

    goBack(app)
    assertShown(["Total today, 0 calories"], in: app)
  }

  @MainActor
  func testAPastMealIsChangedAgainstTheTarget() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou(with: ["-earlierDays"])
    try reachYourGoal(app)
    try saveFirstGoal(app)
    openToday(app)
    openHistory(app)
    let goal = "2 days logged. Target 2,250 calories."
    assertShown(["Last 7 days, 725 calories a day on average. \(goal)"], in: app)

    dayRow("2 meals, 830 calories", in: app).tap()
    assertShown(["Total, 830 of 2,250 calories"], in: app)
    mealRows("Toast, 270 calories", in: app).firstMatch.tap()
    let food = app.buttons["listed-food"].firstMatch
    XCTAssertTrue(food.waitForExistence(timeout: 10))
    food.tap()
    XCTAssertTrue(app.textFields["Calories"].waitForExistence(timeout: 10))
    retype("300", over: "Calories", of: app)
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))
    app.buttons["Save changes"].tap()
    assertShown(["Total, 860 of 2,250 calories"], in: app)
    assertMeal("Toast, 300 calories", in: app)

    goBack(app)
    assertShown(["Last 7 days, 740 calories a day on average. \(goal)"], in: app)
    XCTAssertTrue(dayRow("2 meals, 860 calories", in: app).exists)
  }

  /// The meal that cannot be read is of today, so no earlier total is short.
  @MainActor
  func testAnEarlierDayDoesNotSpeakOfTodaysUnreadableMeal() throws {
    continueAfterFailure = false
    let app = launch(with: ["-damagedMeal"])
    let note = "1 saved meal can't be read. Nothing has been deleted."
    assertShown([note], in: app)
    openHistory(app)
    assertShown(["Last 7 days, 725 calories a day on average. 2 days logged"], in: app)
    XCTAssertFalse(app.staticTexts[note].exists)
    dayRow("2 meals, 830 calories", in: app).tap()
    assertShown(["Total, 830 calories"], in: app)
    XCTAssertFalse(app.staticTexts[note].exists)
  }

  @MainActor
  func testHistoryAndADayCanBeUsedAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = launch(with: largestText)
    openHistory(app)
    try saveProof("s12-history-large")
    let yesterday = dayRow("2 meals, 830 calories", in: app)
    for _ in 0..<10 where !yesterday.isHittable {
      app.swipeUp()
    }
    yesterday.tap()
    assertShown(["Total, 830 calories"], in: app)
    assertMeal("Toast, 270 calories", in: app)
    try saveProof("s12-day-large")
  }

  /// Starts on Today of a store with earlier days.
  @MainActor
  private func launch(with extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString, "-earlierDays"] + extra
    app.launch()
    return app
  }

  @MainActor
  private func openHistory(_ app: XCUIApplication) {
    let history = app.buttons["History"]
    XCTAssertTrue(history.waitForExistence(timeout: 60))
    assertTouchSize(history.frame.height)
    history.tap()
    XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
  }

  /// A day's row, by all that is said after its date, which depends on when the test runs.
  @MainActor
  private func dayRow(_ said: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons.matching(
      NSPredicate(format: "identifier == %@ AND label ENDSWITH %@", "history-day", ", \(said)")
    ).firstMatch
  }

  @MainActor
  private func goBack(_ app: XCUIApplication) {
    app.navigationBars.buttons.firstMatch.tap()
  }
}
