import XCTest

/// A meal added to an earlier day, and one logged again today. Yesterday has breakfast and lunch.
final class MissedMealTests: XCTestCase {
  @MainActor
  func testAMissedMealGoesOnTheOpenedDayAndAMealIsLoggedAgainToday() throws {
    continueAfterFailure = false
    let app = launchEarlierDays()
    openHistory(app)
    dayRow("2 meals, 830 calories", in: app).tap()
    try addMissedMeal("Apple", "80", in: app)
    assertShown(["Total, 910 calories"], in: app)
    assertMeal("Apple, 80 calories", in: app)

    goBack(app)
    XCTAssertTrue(dayRow("3 meals, 910 calories", in: app).waitForExistence(timeout: 10))
    goBack(app)
    assertShown(["Total today, 0 calories"], in: app)

    openHistory(app)
    dayRow("3 meals, 910 calories", in: app).tap()
    try logAgainToday("Toast, 270 calories", in: app)
    goBack(app)
    assertShown(["Total, 910 calories"], in: app)
    goBack(app)
    goBack(app)
    assertShown(["Total today, 270 calories"], in: app)
    assertMeal("Toast, 270 calories", in: app)
  }

  /// Types a meal on the open day, which its screens name.
  @MainActor
  private func addMissedMeal(_ name: String, _ calories: String, in app: XCUIApplication) throws {
    let add = app.buttons["Add a missed meal"]
    XCTAssertTrue(add.waitForExistence(timeout: 10))
    assertTouchSize(add.frame.height)
    add.tap()
    let forDay = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "For "))
    XCTAssertTrue(forDay.firstMatch.waitForExistence(timeout: 10))
    app.buttons["typeItIn"].tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
    type(name, into: "Name", of: app)
    type(calories, into: "Calories", of: app)
    // The first main meal yesterday lacks.
    XCTAssertEqual(app.buttons["meal-type"].firstMatch.label, "Meal, Dinner")
    let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save for "))
      .firstMatch
    XCTAssertTrue(save.exists)
    try saveProof("s12-missed-meal")
    save.tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 30))
  }

  @MainActor
  private func logAgainToday(_ meal: String, in app: XCUIApplication) throws {
    mealRows(meal, in: app).firstMatch.tap()
    let again = app.buttons["Log it again today"]
    XCTAssertTrue(again.waitForExistence(timeout: 10))
    assertTouchSize(again.frame.height)
    again.tap()
    assertShown(["Logged today"], in: app)
    XCTAssertFalse(again.exists)
    try saveProof("s12-log-again")
  }
}
