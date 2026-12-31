import XCTest

/// A screen scrolls by a drag that starts on one of its rows without pressing the row, which iOS
/// does in a sheet unless stopped. Every value is made up.
final class ScrollTests: XCTestCase {
  @MainActor
  func testADragFromAFoodOfAPhotoScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal", with: largestText)
    openLog(app)
    app.buttons["takePhoto"].tap()
    takePhoto(app)
    XCTAssertTrue(app.buttons["Save meal"].waitForExistence(timeout: 30))
    let food = app.buttons["Rice, white, cooked, 1 cup, about 299 calories"]
    XCTAssertTrue(food.waitForExistence(timeout: 10))
    for _ in 0..<10 where !food.isHittable {
      app.swipeUp()
    }
    assertOnlyATapOpens(food, showing: app.buttons["Done"], in: app)
  }

  @MainActor
  func testADragFromASearchResultScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal")
    openSearch(app)
    app.textFields["Search foods"].typeText("bread")
    let food = app.buttons.matching(identifier: "food").element(boundBy: 1)
    XCTAssertTrue(food.waitForExistence(timeout: 30))
    assertOnlyATapOpens(food, showing: app.buttons["Save meal"], in: app)
  }

  /// A slow drag and a quick one that start on `row` scroll its screen and open nothing, and a
  /// tap then opens it, which `opened` shows.
  @MainActor
  private func assertOnlyATapOpens(
    _ row: XCUIElement, showing opened: XCUIElement, in app: XCUIApplication
  ) {
    var from = row.frame.minY
    let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -150)))
    XCTAssertFalse(opened.waitForExistence(timeout: 2), "A slow drag opened the row")
    XCTAssertLessThan(row.frame.minY, from)
    dragBelowTitleBar(row, in: app)
    from = row.frame.minY
    row.swipeUp()
    XCTAssertFalse(opened.waitForExistence(timeout: 2), "A quick drag opened the row")
    XCTAssertLessThan(row.frame.minY, from)
    dragBelowTitleBar(row, in: app)
    row.tap()
    XCTAssertTrue(opened.waitForExistence(timeout: 10))
  }
}
