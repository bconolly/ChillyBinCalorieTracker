import XCTest

/// A saved meal that cannot be read, which the app is asked to leave in a store of its own.
final class DamagedMealTests: XCTestCase {
  @MainActor
  func testTodaySaysAMealCannotBeReadAndStillLogsOne() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString, "-damagedMeal"]
    app.launch()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    let note = "1 saved meal can't be read. Nothing has been deleted."
    assertShown(["Total today, at least 0 calories", note], in: app)
    XCTAssertFalse(app.staticTexts["No meals yet"].exists)

    logMeal("Toast", "250", in: "Calories", of: app)
    assertShown(["Total today, at least 250 calories", note], in: app)
    assertMeal("Toast, 250 calories", in: app)
    try saveProof("s3-damaged-meal")
  }
}
