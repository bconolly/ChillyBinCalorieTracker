import XCTest

/// Steps with meals that more than one test takes. Every value is made up.
extension XCTestCase {
  @MainActor
  func openForm(_ app: XCUIApplication) {
    app.buttons["Log a meal"].tap()
    let choice = app.buttons["Type it in"]
    XCTAssertTrue(choice.waitForExistence(timeout: 10))
    choice.tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  @MainActor
  func type(_ text: String, into field: String, of app: XCUIApplication) {
    app.textFields[field].tap()
    app.textFields[field].typeText(text)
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
}
