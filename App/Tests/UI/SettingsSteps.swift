import XCTest

/// Steps with Settings that more than one test takes.
extension XCTestCase {
  /// Taps the gear of the tab on screen.
  @MainActor
  func openSettings(_ app: XCUIApplication) {
    let gear = app.buttons["Settings"]
    XCTAssertTrue(gear.waitForExistence(timeout: 60))
    XCTAssertGreaterThanOrEqual(gear.frame.width, 44)
    XCTAssertGreaterThanOrEqual(gear.frame.height, 44)
    gear.tap()
    XCTAssertTrue(app.switches["Show energy in kJ"].waitForExistence(timeout: 30))
  }

  @MainActor
  func closeSettings(_ app: XCUIApplication) {
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 30))
  }
}
