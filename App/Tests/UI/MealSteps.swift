import XCTest

/// Steps with meals that more than one test takes. Every value is made up.
extension XCTestCase {
  @MainActor
  func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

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
}
