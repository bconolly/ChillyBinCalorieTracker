import XCTest

/// Today against daily energy, in both units, all in one test so that the app is launched as few
/// times as it can be.
final class TodayTests: XCTestCase {
  @MainActor
  func testTodayIsShownAgainstDailyEnergyInEitherUnitAndWhenOver() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    try setGoalFromToday(app)

    logMeal("Breakfast", "420", in: "Calories", of: app)
    logMeal("Lunch", "820", in: "Calories", of: app)
    assertShown(["Total today, 1,240 of 2,250 calories", "Lunch, 820 calories"], in: app)
    try saveProof("s2-today")

    switchUnit(app)
    assertShown(["Daily energy, 9,414 kilojoules"], in: app)
    openToday(app)
    assertShown(
      ["Total today, 5,188 of 9,414 kilojoules", "Lunch, 3,431 kilojoules"], in: app)
    try saveProof("s2-today-kj")

    logMeal("Snack", "1000", in: "Kilojoules", of: app)
    logMeal("Dinner", "5000", in: "Kilojoules", of: app)
    logMeal("Tea", "100", in: "Kilojoules", of: app)
    let over = "Total today, 11,288 of 9,414 kilojoules"
    assertShown([over, "Show more"], in: app)
    let meals = app.descendants(matching: .any).matching(identifier: "meal")
    XCTAssertEqual(meals.count, 4)
    try saveProof("s2-today-over")
    app.buttons["Show more"].tap()
    assertShown(["Breakfast, 1,757 kilojoules"], in: app)
    XCTAssertEqual(meals.count, 5)

    app.terminate()
    app.launch()
    assertShown([over], in: app)
    // Back again, to see that nothing saved was changed by the unit.
    switchUnit(app)
    assertShown(["Daily energy, 2,250 calories"], in: app)
  }

  /// With no goal, Today shows the total alone and leads to where one is set.
  @MainActor
  private func setGoalFromToday(_ app: XCUIApplication) throws {
    openToday(app)
    assertShown(["Total today, 0 calories"], in: app)
    app.buttons["Set your daily energy"].tap()
    assertOnAboutYou(app)
    try reachYourGoal(app)
    try saveFirstGoal(app)

    openToday(app)
    assertShown(["Total today, 0 of 2,250 calories"], in: app)
    XCTAssertFalse(app.buttons["Set your daily energy"].exists)
  }

  @MainActor
  private func openToday(_ app: XCUIApplication) {
    app.tabBars.buttons["Today"].tap()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 30))
  }

  @MainActor
  private func switchUnit(_ app: XCUIApplication) {
    openGoal(app)
    flip("Show energy in kJ", in: app)
  }
}
