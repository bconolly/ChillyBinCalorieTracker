import XCTest

/// Sprig on Today is as large with a day's meals under it as with one. The first meal of a day
/// earns growth, which changes Sprig's height only: that may not be less than with none. Meals are
/// made up.
final class SprigTodayTests: XCTestCase {
  @MainActor
  func testLoggingMealsNeverMakesSprigSmaller() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    let sprig = element("sprig", in: app)
    XCTAssertTrue(sprig.waitForExistence(timeout: 10))
    let empty = sprig.frame.size
    try saveProof("s3-today-seed")

    logMeal("Breakfast", "400", in: "Calories", of: app)
    assertShown(["Breakfast, 400 calories"], in: app)
    let first = sprig.frame.size
    XCTAssertEqual(first.width, empty.width, accuracy: 0.5)
    XCTAssertGreaterThanOrEqual(first.height, empty.height - 0.5)

    for name in ["Lunch", "Snack", "Dinner"] {
      logMeal(name, "400", in: "Calories", of: app)
    }
    assertShown(["Dinner, 400 calories"], in: app)
    XCTAssertEqual(sprig.frame.width, first.width, accuracy: 0.5)
    XCTAssertEqual(sprig.frame.height, first.height, accuracy: 0.5)
    XCTAssertTrue(app.buttons["Log a meal"].isHittable)
    try saveProof("s3-today-seed-meals")
  }
}
