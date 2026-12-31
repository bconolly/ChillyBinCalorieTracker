import XCTest

/// Today against daily energy, in both units, all in one test so that the app is launched as few
/// times as it can be.
final class TodayTests: XCTestCase {
  @MainActor
  func testTodayIsShownAgainstDailyEnergyInEitherUnitAndWhenOver() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    try changeAMealOfTwoFoods(app)
    try setGoalFromToday(app)

    logMeal("Breakfast", "420", in: "Calories", of: app)
    logMeal("Lunch", "820", in: "Calories", of: app)
    assertShown(["Total today, 1,240 of 2,250 calories"], in: app)
    assertMeal("Lunch, 820 calories", in: app)
    try saveProof("s2-today")
    try assertLogAgainFromAnOpenMealAndDiscard(app)

    switchUnit(app)
    assertShown(["Daily energy, 9,414 kilojoules"], in: app)
    openToday(app)
    assertShown(["Total today, 5,188 of 9,414 kilojoules"], in: app)
    assertMeal("Lunch, 3,431 kilojoules", in: app)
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
    assertMeal("Breakfast, 1,757 kilojoules", in: app)
    XCTAssertEqual(meals.count, 5)

    app.terminate()
    app.launch()
    assertShown([over], in: app)
    // Back again, to see that nothing saved was changed by the unit.
    switchUnit(app)
    assertShown(["Daily energy, 2,250 calories"], in: app)
  }

  /// A recent meal of one food, tapped from an open meal, is filled in to be logged again and
  /// does not open that meal. A change to the open meal is then discarded.
  @MainActor
  private func assertLogAgainFromAnOpenMealAndDiscard(_ app: XCUIApplication) throws {
    // Not the meal with a food named "Lunch", which choosing a type could tap in place of the menu.
    mealRows("Breakfast, 420 calories", in: app).firstMatch.tap()
    XCTAssertTrue(app.buttons["searchFoods"].waitForExistence(timeout: 10))
    app.buttons["searchFoods"].tap()
    let recent = app.buttons.matching(identifier: "recent-meal").firstMatch
    XCTAssertTrue(recent.waitForExistence(timeout: 30))
    recent.tap()
    let again = app.navigationBars["Log again"]
    XCTAssertTrue(again.waitForExistence(timeout: 10))
    XCTAssertEqual(app.textFields["Name"].value as? String, "Lunch")
    again.buttons.firstMatch.tap()
    let search = app.navigationBars["Search foods"]
    XCTAssertTrue(search.waitForExistence(timeout: 10))
    search.buttons.firstMatch.tap()
    XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))

    _ = try chooseAnotherType(app)
    app.buttons["Cancel"].tap()
    let question = app.alerts["Discard your changes?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Discard changes"].tap()
    XCTAssertTrue(app.buttons["Save changes"].waitForNonExistence(timeout: 10))
    assertMeal("Breakfast, 420 calories", in: app)
  }

  /// A meal of two foods, changed food by food and then deleted, which leaves nothing logged.
  @MainActor
  private func changeAMealOfTwoFoods(_ app: XCUIApplication) throws {
    openToday(app)
    openForm(app)
    type("Toast", into: "Name", of: app)
    type("200", into: "Calories", of: app)
    app.buttons["Add another food"].tap()
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    typeFood("Jam", "50", in: app)
    app.buttons["Save meal"].tap()
    let saved = "Toast and Jam, 250 calories"
    assertMeal(saved, in: app)
    assertShown(["Total today, 250 calories"], in: app)
    try saveProof("s9-today-meals")

    mealRows(saved, in: app).firstMatch.tap()
    XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))
    changeFoods(app)
    let type = try chooseAnotherType(app)
    XCTAssertTrue(app.navigationBars[String(type.dropFirst("Meal, ".count))].exists)
    try saveProof("s9-change-meal")
    assertLeavingAsks(app)
    app.buttons["Save changes"].tap()
    let changed = "Honey and Tea, 70 calories"
    assertMeal(changed, in: app)
    assertShown(["Total today, 70 calories"], in: app)
    let row = mealRows(changed, in: app).firstMatch
    XCTAssertTrue(row.label.hasPrefix(String(type.dropFirst("Meal, ".count))))
    delete(row, in: app)
  }

  /// Renames a food, which leaves its energy, then changes that, adds one and takes one off.
  @MainActor
  private func changeFoods(_ app: XCUIApplication) {
    changeFood("Jam, 50 calories", "Name", to: "Honey", in: app)
    assertShown(["Honey, 50 calories", "Total, 250 calories"], in: app)
    changeFood("Honey, 50 calories", "Calories", to: "60", in: app)
    assertShown(["Honey, 60 calories", "Total, 260 calories"], in: app)
    typeFood("Tea", "10", keep: "Save changes", in: app)
    assertShown(["Total, 270 calories"], in: app)
    app.buttons["Remove Toast"].tap()
    assertShown(["Total, 70 calories"], in: app)
  }

  @MainActor
  private func changeFood(
    _ food: String, _ field: String, to text: String, in app: XCUIApplication
  ) {
    app.buttons[food].tap()
    XCTAssertTrue(app.textFields[field].waitForExistence(timeout: 10))
    // A tap on the tab would drop the changes to the meal.
    let tab = app.tabBars.buttons["Today"]
    XCTAssertFalse(tab.exists && tab.isHittable)
    retype(text, over: field, of: app)
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Save changes"].waitForExistence(timeout: 10))
  }

  /// With changes made, a swipe back does nothing, from the edge or the middle, and "Cancel"
  /// asks.
  @MainActor
  private func assertLeavingAsks(_ app: XCUIApplication) {
    let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
    // On the total, which is not tapped, so that the press opens nothing wherever the rows are.
    let middle = element("meal-total", in: app)
      .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    for start in [edge, middle] {
      let across = app.frame.width * 0.95 - start.screenPoint.x
      start.press(
        forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: across, dy: 0)))
      XCTAssertFalse(app.buttons["Save changes"].waitForNonExistence(timeout: 3))
    }
    app.buttons["Cancel"].tap()
    let question = app.alerts["Discard your changes?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Keep editing"].tap()
    XCTAssertTrue(question.waitForNonExistence(timeout: 10))
    assertShown(["Total, 70 calories"], in: app)
  }

  @MainActor
  private func delete(_ row: XCUIElement, in app: XCUIApplication) {
    row.tap()
    XCTAssertTrue(app.buttons["Delete meal"].waitForExistence(timeout: 10))
    app.buttons["Delete meal"].tap()
    let question = app.alerts["Delete this meal?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Delete"].tap()
    XCTAssertTrue(app.staticTexts["No meals yet"].waitForExistence(timeout: 30))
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
  private func switchUnit(_ app: XCUIApplication) {
    openGoal(app)
    openSettings(app)
    flip("Show energy in kJ", in: app)
    closeSettings(app)
  }
}
