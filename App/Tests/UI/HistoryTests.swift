import XCTest

/// Earlier days, which the app is asked to leave in a store of its own: two meals yesterday, one
/// the day before and one on each of a month of days some weeks back. Every value is made up.
final class HistoryTests: XCTestCase {
  @MainActor
  func testAnEarlierDayIsOpenedAndAMealOfItDeleted() throws {
    continueAfterFailure = false
    let app = openHistory()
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
  func testHistoryAndADayCanBeUsedAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = openHistory(with: largestText)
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

  @MainActor
  private func openHistory(with extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString, "-earlierDays"] + extra
    app.launch()
    let history = app.buttons["History"]
    XCTAssertTrue(history.waitForExistence(timeout: 60))
    assertTouchSize(history.frame.height)
    history.tap()
    XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
    return app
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
