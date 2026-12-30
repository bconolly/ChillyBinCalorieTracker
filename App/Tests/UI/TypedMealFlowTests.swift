import XCTest

final class TypedMealFlowTests: XCTestCase {
  /// An app with a store of its own, so that nothing real is read or changed.
  @MainActor
  private func launched() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    return app
  }

  @MainActor
  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  @MainActor
  private func openForm(_ app: XCUIApplication) {
    app.buttons["Log a meal"].tap()
    let choice = app.buttons["Type it in"]
    XCTAssertTrue(choice.waitForExistence(timeout: 10))
    choice.tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  @MainActor
  private func type(_ text: String, into field: String, of app: XCUIApplication) {
    app.textFields[field].tap()
    app.textFields[field].typeText(text)
  }

  @MainActor
  private func assertToastOnToday(_ app: XCUIApplication) {
    let total = element("total", in: app)
    XCTAssertTrue(total.waitForExistence(timeout: 30))
    XCTAssertTrue(total.label.contains("250 Cal"), total.label)
    let meals = app.descendants(matching: .any).matching(identifier: "meal")
    XCTAssertEqual(meals.count, 1)
    XCTAssertEqual(meals.firstMatch.label, "Toast, 250 Cal")
    XCTAssertTrue(element("sprig", in: app).exists)
  }

  @MainActor
  func testATypedMealShowsOnTodayAndIsStillThereAfterRelaunch() throws {
    let app = launched()
    openForm(app)
    type("Toast", into: "Name", of: app)
    type("250", into: "Calories", of: app)
    try saveProof("s1-type")
    // Tapped twice, which must still save one meal.
    app.buttons["Save meal"].doubleTap()
    assertToastOnToday(app)

    app.terminate()
    app.launch()
    assertToastOnToday(app)
    try saveProof("s1-today")
  }

  @MainActor
  func testTodayWithNoMealsSaysWhatWillAppear() throws {
    let app = launched()
    let total = element("total", in: app)
    XCTAssertTrue(total.waitForExistence(timeout: 30))
    XCTAssertTrue(total.label.contains("0 Cal"), total.label)
    XCTAssertTrue(app.staticTexts["No meals yet"].exists)
    XCTAssertTrue(app.staticTexts["Log a meal to see its calories here."].exists)
    XCTAssertTrue(element("sprig", in: app).exists)
    try saveProof("s1-today-empty")
  }

  @MainActor
  func testARefusedEntryIsExplainedAndKept() throws {
    let app = launched()
    openForm(app)
    type("99999", into: "Calories", of: app)
    app.buttons["Save meal"].tap()
    XCTAssertTrue(app.staticTexts["Enter a name."].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Use a whole number from 0 to 20,000."].exists)
    XCTAssertEqual(app.textFields["Calories"].value as? String, "99999")
    try saveProof("s1-refused")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.staticTexts["No meals yet"].waitForExistence(timeout: 10))
  }
}
