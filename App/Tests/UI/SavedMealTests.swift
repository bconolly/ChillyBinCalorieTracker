import XCTest

/// Meals saved from earlier days, then added in a tap. Every value is made up.
final class SavedMealTests: XCTestCase {
  @MainActor
  func testAMealIsSavedRenamedRemovedAndAddedInATap() throws {
    continueAfterFailure = false
    let app = launchEarlierDays()
    openHistory(app)
    dayRow("2 meals, 830 calories", in: app).tap()
    try save("Toast, 270 calories", as: "Breakfast toast", in: app, proof: "s12-save-meal")
    // Opened again, it is known to be kept.
    mealRows("Toast, 270 calories", in: app).firstMatch.tap()
    assertShown(["Already in my meals as Breakfast toast"], in: app)
    XCTAssertFalse(app.buttons["Save to my meals"].exists)
    goBack(app)
    try save("Chicken sandwich, 560 calories", in: app)
    goBack(app)
    for (total, meal) in [("1 meal, 620", "Porridge, 620"), ("1 meal, 300", "Soup, 300")] {
      let row = dayRow("\(total) calories", in: app)
      for _ in 0..<10 where !row.isHittable {
        app.swipeUp()
      }
      row.tap()
      try save("\(meal) calories", in: app)
      goBack(app)
    }
    goBack(app)

    // The latest three are on the panel.
    openLog(app)
    assertAdd("Chicken sandwich, 560", in: app)
    assertAdd("Porridge, 620", in: app)
    assertAdd("Soup, 300", in: app)
    XCTAssertFalse(app.buttons["Add Breakfast toast, 270 calories"].exists)
    try saveProof("s12-log-saved")
    try renameAndRemove(in: app)

    app.buttons["Add Oats, 620 calories"].tap()
    assertShown(["Total today, 620 calories"], in: app)
    assertMeal("Porridge, 620 calories", in: app)

    openHistory(app)
    dayRow("2 meals, 830 calories", in: app).tap()
    app.buttons["Add a missed meal"].tap()
    let add = app.buttons["Add Chicken sandwich, 560 calories"]
    XCTAssertTrue(add.waitForExistence(timeout: 10))
    // With three saved there is nothing more to see, and the way to the list stays.
    XCTAssertTrue(app.buttons["Edit my meals"].exists)
    add.tap()
    assertShown(["Total, 1,390 calories"], in: app)
    goBack(app)
    goBack(app)
    assertShown(["Total today, 620 calories"], in: app)
  }

  @MainActor
  func testASavedMealCanBeAddedAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = launchEarlierDays(with: largestText)
    openHistory(app)
    let yesterday = dayRow("2 meals, 830 calories", in: app)
    for _ in 0..<10 where !yesterday.isHittable {
      app.swipeUp()
    }
    yesterday.tap()
    try save("Toast, 270 calories", in: app)
    goBack(app)
    goBack(app)
    openLog(app)
    assertAdd("Toast, 270", in: app)
    try saveProof("s12-log-saved-large")
    app.buttons["Add Toast, 270 calories"].tap()
    assertShown(["Total today, 270 calories"], in: app)
  }

  /// Opens a meal of the day shown, keeps it, under `name` where one is given, and goes back.
  @MainActor
  private func save(
    _ meal: String, as name: String? = nil, in app: XCUIApplication, proof: String? = nil
  ) throws {
    let row = mealRows(meal, in: app).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 30), meal)
    row.tap()
    let save = app.buttons["Save to my meals"]
    dragAboveSaveChanges(save, in: app)
    assertTouchSize(save.frame.height)
    if let name {
      dragAboveSaveChanges(app.textFields["Name"], in: app)
      retype(name, over: "Name", of: app)
    }
    save.tap()
    assertShown(["Saved to my meals"], in: app)
    if let proof { try saveProof(proof) }
    goBack(app)
  }

  @MainActor
  private func assertAdd(_ said: String, in app: XCUIApplication) {
    let add = app.buttons["Add \(said) calories"]
    XCTAssertTrue(add.waitForExistence(timeout: 10), said)
    assertTouchSize(add.frame.height)
    assertTouchSize(add.frame.width)
    // The button's own frame, not the row's, whose centre a tap would miss the button by.
    XCTAssertLessThan(add.frame.width, app.frame.width / 2, said)
  }

  /// From the panel to the list of all four and back to a sheet that shows it.
  @MainActor
  private func renameAndRemove(in app: XCUIApplication) throws {
    app.buttons["See all 4"].tap()
    XCTAssertTrue(app.navigationBars["My meals"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.navigationBars.buttons["Done"].exists)
    assertAdd("Breakfast toast, 270", in: app)
    try saveProof("s12-my-meals")

    // Its one food says no more than its name, so it is said once.
    open("Porridge, 620", in: app)
    retype("Oats", over: "Name", of: app)
    // Leaving now would lose the name, so it is asked about.
    app.navigationBars.buttons["Cancel"].tap()
    app.alerts["Discard your changes?"].buttons["Keep editing"].tap()
    app.buttons["Save name"].tap()
    XCTAssertTrue(app.buttons["Add Oats, 620 calories"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.alerts.firstMatch.exists)

    open("Breakfast toast, ", in: app)
    app.buttons["Remove from my meals"].tap()
    app.alerts["Remove from my meals?"].buttons["Remove"].tap()
    XCTAssertTrue(app.navigationBars["My meals"].waitForExistence(timeout: 10))
    XCTAssertTrue(
      app.buttons["Add Breakfast toast, 270 calories"].waitForNonExistence(timeout: 10))
  }

  /// Taps a saved meal's words, which open it.
  @MainActor
  private func open(_ start: String, in app: XCUIApplication) {
    let words = app.buttons.matching(
      NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "saved-meal", start)
    ).firstMatch
    XCTAssertTrue(words.waitForExistence(timeout: 10), start)
    words.tap()
  }
}
