import XCTest

/// Logging from the food list, all in one test so that the app is launched once. Foods and figures
/// are the table's own.
final class FindFoodFlowTests: XCTestCase {
  private let bread = "Bread, white, toasted"
  private let slice = "1 slice, regular, 27 g"

  @MainActor
  func testAFoodIsFoundMeasuredAndSavedAndAMissingOneCanBeTyped() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()

    try saveBread(app)
    try showMore(app)
    try typeWhatIsMissing(app)
  }

  /// Ends on Today, with two slices saved.
  @MainActor
  private func saveBread(_ app: XCUIApplication) throws {
    openLog(app)
    try assertShortPanel(app)
    app.buttons["searchFoods"].tap()
    XCTAssertTrue(app.textFields["Search foods"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Type it in"].exists)
    // Typed with no tap first, as the field has the keys on opening.
    app.textFields["Search foods"].typeText("white toasted")
    // 1,241 kJ per 100 g, by 27 g.
    let row = app.buttons["\(bread), \(slice), 80 calories"]
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    try saveProof("s7-find-food")
    row.tap()

    assertEnergy("80 calories", in: app)
    XCTAssertTrue(app.buttons[slice].isSelected)
    app.buttons["More serves"].tap()
    assertEnergy("160 calories", in: app)
    let credit = NSPredicate(format: "label BEGINSWITH %@", "Food data adapted from AUSNUT 2023")
    XCTAssertTrue(app.staticTexts.matching(credit).firstMatch.exists)
    assertShown(["CC BY 4.0 licence", "AUSNUT 2023 data"], in: app)
    try saveProof("s7-food-serve")
    try enterGrams(app)

    app.buttons[slice].tap()
    assertEnergy("160 calories", in: app)
    // Tapped twice, which must still save one meal.
    app.buttons["Save meal"].doubleTap()
    assertShown(["\(bread), 160 calories", "Total today, 160 calories"], in: app)
    XCTAssertEqual(app.buttons.matching(identifier: "meal").count, 1)
  }

  @MainActor
  private func enterGrams(_ app: XCUIApplication) throws {
    app.buttons["Grams"].tap()
    XCTAssertTrue(app.staticTexts["Enter the weight in grams."].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Save meal"].isEnabled)
    XCTAssertFalse(app.descendants(matching: .any)["energy"].exists)
    // Typed with no tap first, as the field takes the keys when it appears.
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
    let grams = app.textFields["Weight in grams"]
    grams.typeText("100")
    // 1,241 kJ
    assertEnergy("297 calories", in: app)
    XCTAssertTrue(app.buttons["Save meal"].isEnabled)
    assertWhole(under: grams, in: app)
    try saveProof("s7-food-grams")
  }

  /// With the number pad up, the figure and its unit are all there between the field and the
  /// button, and the name and first serve are still in sight above them.
  @MainActor
  private func assertWhole(under grams: XCUIElement, in app: XCUIApplication) {
    let energy = app.descendants(matching: .any)["energy"].firstMatch.frame
    let save = app.buttons["Save meal"].frame
    XCTAssertGreaterThan(energy.height, 40)
    XCTAssertLessThanOrEqual(energy.maxY, save.minY)
    XCTAssertLessThanOrEqual(save.maxY, app.keyboards.firstMatch.frame.minY)
    XCTAssertTrue(grams.isHittable)
    XCTAssertLessThanOrEqual(grams.frame.maxY, energy.minY)
    // Nothing scrolls, so these frames are where the things are drawn.
    let name = app.staticTexts[bread].firstMatch.frame
    XCTAssertGreaterThanOrEqual(name.minY, app.navigationBars.buttons.firstMatch.frame.maxY)
    XCTAssertLessThanOrEqual(app.buttons[slice].frame.maxY, grams.frame.minY)
  }

  /// "bread" matches far more foods than are first listed.
  @MainActor
  private func showMore(_ app: XCUIApplication) throws {
    openSearch(app)
    app.textFields["Search foods"].typeText("bread")
    let foods = app.buttons.matching(identifier: "food")
    let more = app.buttons["Show more"]
    XCTAssertTrue(more.waitForExistence(timeout: 30))
    XCTAssertEqual(foods.count, 20)
    // In reach without scrolling, however long the list.
    XCTAssertTrue(app.buttons["Type it in"].isHittable)
    for _ in 0..<15 where !more.isHittable {
      app.swipeUp()
    }
    more.tap()
    XCTAssertTrue(foods.element(boundBy: 39).waitForExistence(timeout: 10))
    XCTAssertEqual(foods.count, 40)
    app.buttons["Cancel"].tap()
  }

  @MainActor
  private func typeWhatIsMissing(_ app: XCUIApplication) throws {
    openSearch(app)
    app.textFields["Search foods"].typeText("kumquat lamington")
    assertShown(["No food in the list matches “kumquat lamington”."], in: app)
    XCTAssertTrue(app.staticTexts["The name will be filled in for you."].exists)
    try saveProof("s7-no-match")
    app.buttons["Type it in"].tap()
    let name = app.textFields["Name"]
    XCTAssertTrue(name.waitForExistence(timeout: 10))
    XCTAssertEqual(name.value as? String, "kumquat lamington")
  }

  /// The panel is there with both ways, low on the screen with Today behind it.
  @MainActor
  private func assertShortPanel(_ app: XCUIApplication) throws {
    let counted = NSPredicate(
      format: "identifier == %@ AND label CONTAINS %@", "searchFoods", "Pick from 3,739 foods")
    XCTAssertTrue(app.buttons.matching(counted).firstMatch.waitForExistence(timeout: 30))
    let search = app.buttons["searchFoods"].frame
    XCTAssertGreaterThan(search.minY, app.frame.midY)
    XCTAssertLessThanOrEqual(search.maxY, app.buttons["typeItIn"].frame.minY)
    XCTAssertTrue(app.buttons["typeItIn"].isHittable)
    try saveProof("s3-log-a-meal")
  }

  @MainActor
  private func assertEnergy(_ text: String, in app: XCUIApplication) {
    let energy = app.descendants(matching: .any)["energy"].firstMatch
    XCTAssertTrue(energy.waitForExistence(timeout: 10))
    XCTAssertEqual(energy.label, text)
  }
}

/// Logging a meal again from the latest ones. Every value is made up.
final class RecentMealsFlowTests: XCTestCase {
  @MainActor
  func testARecentMealIsCheckedAndLoggedAgain() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    for (name, calories) in [
      ("Banana", "90"), ("Flat white", "120"), ("Toast", "160"), ("Banana", "90"),
    ] {
      logMeal(name, calories, in: "Calories", of: app)
    }

    openSearch(app)
    try assertRecent(app)
    openToast(app)
    // Back and out again without saving, which stores nothing.
    app.navigationBars.buttons.firstMatch.tap()
    app.buttons["Cancel"].tap()
    assertShown(["Total today, 460 calories"], in: app)

    openSearch(app)
    openToast(app)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 620 calories"], in: app)
    XCTAssertEqual(
      app.buttons.matching(NSPredicate(format: "label == %@", "Toast, 160 calories")).count, 2)
  }

  /// Three different meals, newest first, which typing takes away and clearing brings back.
  @MainActor
  private func assertRecent(_ app: XCUIApplication) throws {
    let rows = app.buttons.matching(identifier: "recent-meal")
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 30))
    XCTAssertTrue(app.staticTexts["Recent"].exists)
    XCTAssertEqual(
      rows.allElementsBoundByIndex.map { $0.label },
      ["Banana, 90 calories", "Toast, 160 calories", "Flat white, 120 calories"])
    XCTAssertEqual(app.textFields["Search foods"].placeholderValue, "Search foods")
    try saveProof("s3-recent-meals")
    app.textFields["Search foods"].typeText("bread")
    XCTAssertTrue(app.buttons.matching(identifier: "food").firstMatch.waitForExistence(timeout: 30))
    XCTAssertEqual(rows.count, 0)
    app.buttons["Clear search"].tap()
    XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
    XCTAssertEqual(rows.count, 3)
  }

  /// Ends on the meal filled in, to be checked.
  @MainActor
  private func openToast(_ app: XCUIApplication) {
    // By identifier too, as Today behind the sheet has a row that reads the same.
    let wanted = NSPredicate(
      format: "identifier == %@ AND label == %@", "recent-meal", "Toast, 160 calories")
    let row = app.buttons.matching(wanted).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    row.tap()
    let name = app.textFields["Name"]
    XCTAssertTrue(name.waitForExistence(timeout: 10))
    XCTAssertEqual(name.value as? String, "Toast")
    XCTAssertEqual(app.textFields["Calories"].value as? String, "160")
  }
}
