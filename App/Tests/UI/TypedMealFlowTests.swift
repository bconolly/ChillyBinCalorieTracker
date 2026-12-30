import XCTest

/// The one test of the screens, so that the app is launched as few times as it can be.
final class TypedMealFlowTests: XCTestCase {
  private let refusedCalories = "Use a whole number from 0 to 20,000."

  @MainActor
  func testAnEmptyTodayThenARefusedEntryThenASavedMealThatIsStillThereAfterRelaunch() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    // A store of its own, so that nothing real is read or changed.
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()

    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    XCTAssertTrue(app.staticTexts["Today"].exists)
    assertTotal("0 Cal", in: app)
    XCTAssertTrue(app.staticTexts["No meals yet"].exists)
    XCTAssertTrue(app.staticTexts["Log a meal to see its calories here."].exists)
    XCTAssertTrue(element("sprig", in: app).exists)
    try saveProof("s1-today-empty")

    openForm(app)
    type("99999", into: "Calories", of: app)
    app.buttons["Save meal"].tap()
    XCTAssertTrue(app.staticTexts["Enter a name."].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts[refusedCalories].exists)
    XCTAssertEqual(app.textFields["Calories"].value as? String, "99999")
    try saveProof("s1-refused")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.staticTexts["No meals yet"].waitForExistence(timeout: 10))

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
  private func assertTotal(_ text: String, in app: XCUIApplication) {
    let total = element("total", in: app)
    XCTAssertTrue(total.waitForExistence(timeout: 30))
    XCTAssertEqual(total.label, "Total today, \(text)")
  }

  @MainActor
  private func assertToastOnToday(_ app: XCUIApplication) {
    let meals = app.descendants(matching: .any).matching(identifier: "meal")
    XCTAssertTrue(meals.firstMatch.waitForExistence(timeout: 30))
    XCTAssertEqual(meals.count, 1)
    XCTAssertEqual(meals.firstMatch.label, "Toast, 250 Cal")
    assertTotal("250 Cal", in: app)
    XCTAssertTrue(element("sprig", in: app).exists)
  }

  /// Saves what is on screen where CI picks up its proof.
  @MainActor
  private func saveProof(_ name: String) throws {
    let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["PROOF_DIR"])
    try XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
  }
}
