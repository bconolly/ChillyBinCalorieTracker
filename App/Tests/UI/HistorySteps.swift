import XCTest

/// Steps with History that more than one test takes, on the earlier days the app is asked to
/// leave in a store of its own: two meals yesterday, one the day before and one on each of a month
/// of days some weeks back. Every value is made up.
extension XCTestCase {
  /// Starts on Today of a store with earlier days.
  @MainActor
  func launchEarlierDays(with extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString, "-earlierDays"] + extra
    app.launch()
    return app
  }

  @MainActor
  func openHistory(_ app: XCUIApplication) {
    let history = app.buttons["History"]
    XCTAssertTrue(history.waitForExistence(timeout: 60))
    assertTouchSize(history.frame.height)
    history.tap()
    XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 10))
  }

  /// A day's row, by all that is said after its date, which depends on when the test runs.
  @MainActor
  func dayRow(_ said: String, in app: XCUIApplication) -> XCUIElement {
    app.buttons.matching(
      NSPredicate(format: "identifier == %@ AND label ENDSWITH %@", "history-day", ", \(said)")
    ).firstMatch
  }

  @MainActor
  func goBack(_ app: XCUIApplication) {
    app.navigationBars.buttons.firstMatch.tap()
  }
}
