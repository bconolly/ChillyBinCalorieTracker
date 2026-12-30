import XCTest

/// Sprig on Today is as large with a day's meals under it as with none. Meals are made up.
final class SprigTodayTests: XCTestCase {
  @MainActor
  func testLoggingMealsNeverChangesSprigsSize() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
    let sprig = element("sprig", in: app)
    XCTAssertTrue(sprig.waitForExistence(timeout: 10))
    let empty = sprig.frame.size
    try saveProof("s3-today-seed")

    for name in ["Breakfast", "Lunch", "Snack", "Dinner"] {
      logMeal(name, "400", in: "Calories", of: app)
    }
    assertShown(["Dinner, 400 calories"], in: app)
    XCTAssertEqual(sprig.frame.width, empty.width, accuracy: 0.5)
    XCTAssertEqual(sprig.frame.height, empty.height, accuracy: 0.5)
    XCTAssertTrue(app.buttons["Log a meal"].isHittable)
    try saveProof("s3-today-seed-meals")
  }
}
