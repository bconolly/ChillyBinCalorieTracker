import XCTest

/// Typing a meal, all in one test so that the app is launched as few times as it can be.
final class TypedMealFlowTests: XCTestCase {
  private let refusedCalories = "Use a whole number from 0 to 20,000."

  @MainActor
  func testAMealIsRefusedThenSavedKeptOverRelaunchThenChangedAndDeleted() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    // A store of its own, so that nothing real is read or changed.
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()

    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    XCTAssertTrue(app.staticTexts["Today"].exists)
    assertTotal("0 calories", in: app)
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

    try changeToast(app)
    try deleteJamToast(app)
  }

  @MainActor
  private func changeToast(_ app: XCUIApplication) throws {
    mealRows("Toast, 250 calories", in: app).firstMatch.tap()
    let save = app.buttons["Save changes"]
    XCTAssertTrue(save.waitForExistence(timeout: 10))
    app.buttons["Toast, 250 calories"].tap()
    XCTAssertTrue(app.textFields["Calories"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.textFields["Calories"].value as? String, "250")
    try saveProof("s2-change-food")
    retype("Jam toast", over: "Name", of: app)
    retype("300", over: "Calories", of: app)
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Jam toast, 300 calories"].waitForExistence(timeout: 10))
    try saveProof("s2-edit-meal")
    save.tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 30))
    assertMeal("Jam toast, 300 calories", in: app)
    assertTotal("300 calories", in: app)
  }

  /// Cancelled first, which must leave the meal and the form as they were.
  @MainActor
  private func deleteJamToast(_ app: XCUIApplication) throws {
    mealRows("Jam toast, 300 calories", in: app).firstMatch.tap()
    let delete = app.buttons["Delete meal"]
    XCTAssertTrue(delete.waitForExistence(timeout: 10))
    delete.tap()
    let question = app.alerts["Delete this meal?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    try saveProof("s2-delete-meal")
    question.buttons["Cancel"].tap()
    XCTAssertTrue(question.waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Jam toast, 300 calories"].exists)

    delete.tap()
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    question.buttons["Delete"].tap()
    XCTAssertTrue(app.staticTexts["No meals yet"].waitForExistence(timeout: 30))
    assertTotal("0 calories", in: app)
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
    XCTAssertTrue(meals.firstMatch.label.hasSuffix(", Toast, 250 calories"))
    assertTotal("250 calories", in: app)
    XCTAssertTrue(element("sprig", in: app).exists)
  }
}
