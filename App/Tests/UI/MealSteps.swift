import XCTest

/// Steps with meals that more than one test takes. Every value is made up.
extension XCTestCase {
  @MainActor
  func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// Launch arguments for the largest text the phone offers.
  var largestText: [String] {
    ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
  }

  /// Drags the screen down until `element`, scrolled past, is clear of the title bar.
  @MainActor
  func dragBelowTitleBar(_ element: XCUIElement, in app: XCUIApplication) {
    let top = app.navigationBars.firstMatch.frame.maxY
    for _ in 0..<10 where element.frame.minY < top {
      drag(app, from: 0.4, to: 0.55)
    }
    XCTAssertGreaterThanOrEqual(element.frame.minY, top)
  }

  /// Drags an opened meal up until `element` is clear of "Save changes", which is pinned at the
  /// foot and would take a tap on what lies behind it.
  @MainActor
  func dragAboveSaveChanges(_ element: XCUIElement, in app: XCUIApplication) {
    let save = app.buttons["Save changes"]
    XCTAssertTrue(element.waitForExistence(timeout: 10))
    for _ in 0..<10 where element.frame.maxY > save.frame.minY {
      drag(app, from: 0.55, to: 0.4)
    }
    XCTAssertLessThanOrEqual(element.frame.maxY, save.frame.minY)
  }

  /// A short slow drag, so that the screen is not flung past what is looked for. The heights are
  /// parts of the screen's.
  @MainActor
  private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from)).press(
      forDuration: 0.1,
      thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
  }

  @MainActor
  func openToday(_ app: XCUIApplication) {
    app.tabBars.buttons["Today"].tap()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 30))
  }

  /// Starts the app on an empty store of its own, with what the camera and the model do scripted.
  @MainActor
  func launch(camera: String, with extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments =
      ["-temporaryStore", UUID().uuidString, "-scriptedCamera", camera] + extra
    app.launch()
    return app
  }

  /// Presses "Take photo", once the camera is ready.
  @MainActor
  func takePhoto(_ app: XCUIApplication) {
    let take = app.buttons["Take photo"]
    XCTAssertTrue(take.waitForExistence(timeout: 10))
    waitUntilEnabled(take)
    take.tap()
  }

  @MainActor
  func waitUntilEnabled(_ element: XCUIElement) {
    let enabled = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "isEnabled == true"), object: element)
    XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 10), .completed)
  }

  /// Opens the panel of ways to log a meal.
  @MainActor
  func openLog(_ app: XCUIApplication) {
    let log = app.buttons["Log a meal"]
    XCTAssertTrue(log.waitForExistence(timeout: 60))
    log.tap()
    XCTAssertTrue(app.buttons["searchFoods"].waitForExistence(timeout: 10))
  }

  @MainActor
  func openSearch(_ app: XCUIApplication) {
    openLog(app)
    app.buttons["searchFoods"].tap()
    XCTAssertTrue(app.textFields["Search foods"].waitForExistence(timeout: 10))
  }

  @MainActor
  func openForm(_ app: XCUIApplication) {
    openLog(app)
    app.buttons["typeItIn"].tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  @MainActor
  func type(_ text: String, into field: String, of app: XCUIApplication) {
    let box = app.textFields[field]
    box.tap()
    let held = box.value as? String ?? ""
    let before = held == box.placeholderValue ? "" : held
    box.typeText(text)
    let typed = before + text.trimmingCharacters(in: .newlines)
    XCTAssertTrue(holds(box, typed), "\(field): \(String(describing: box.value))")
  }

  /// Waits a little for the field to hold `text`.
  @MainActor
  private func holds(_ box: XCUIElement, _ text: String) -> Bool {
    let shown = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value == %@", text), object: box)
    return XCTWaiter.wait(for: [shown], timeout: 5) == .completed
  }

  /// Clears what the field holds first. The tap is at its end, so that the cursor goes there.
  @MainActor
  func retype(_ text: String, over field: String, of app: XCUIApplication) {
    let box = app.textFields[field]
    box.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    let old = box.value as? String ?? ""
    let clear = String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)
    box.typeText(clear + text)
  }

  /// `field` is the unit the energy is typed in.
  @MainActor
  func logMeal(_ name: String, _ energy: String, in field: String, of app: XCUIApplication) {
    openForm(app)
    type(name, into: "Name", of: app)
    type(energy, into: field, of: app)
    app.buttons["Save meal"].tap()
    XCTAssertTrue(app.buttons["Save meal"].waitForNonExistence(timeout: 30))
  }

  /// A meal's row on Today, by all that is said after its type, which depends on when the test
  /// runs.
  @MainActor
  func mealRows(_ said: String, in app: XCUIApplication) -> XCUIElementQuery {
    app.buttons.matching(
      NSPredicate(format: "identifier == %@ AND label ENDSWITH %@", "meal", ", \(said)"))
  }

  @MainActor
  func assertMeal(_ said: String, in app: XCUIApplication) {
    XCTAssertTrue(mealRows(said, in: app).firstMatch.waitForExistence(timeout: 30), said)
  }

  /// Types a food to add to a meal that is open, and ends back on it, where the button is
  /// `keep`. Nothing is saved from the form.
  @MainActor
  func typeFood(
    _ name: String, _ calories: String, keep: String = "Save meal", in app: XCUIApplication
  ) {
    app.buttons["typeItIn"].tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons[keep].exists)
    XCTAssertFalse(app.buttons["Add another food"].exists)
    type(name, into: "Name", of: app)
    type(calories, into: "Calories", of: app)
    app.buttons["Add to meal"].tap()
    XCTAssertTrue(app.buttons[keep].waitForExistence(timeout: 10))
  }

  /// Chooses a type other than the one shown, as what is filled in depends on the time the test
  /// runs. Gives what the row then reads.
  @MainActor
  func chooseAnotherType(_ app: XCUIApplication) throws -> String {
    let shown = app.buttons["meal-type"].firstMatch.label
    let other = shown == "Meal, Lunch" ? "Dinner" : "Lunch"
    try choose(other, from: shown, to: "Meal, \(other)", in: app)
    return "Meal, \(other)"
  }
}
