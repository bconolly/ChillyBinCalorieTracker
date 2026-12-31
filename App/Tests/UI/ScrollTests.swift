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

  // The panel has a scroll view of its own. It is not dragged back, which could pull it closed,
  // so each drag has a panel just opened.

  @MainActor
  func testASlowDragFromAWayToLogAMealScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let (app, way) = openPanel()
    assertADragOpensNothing(from: way, onPanelOf: app) { dragSlowly(way) }
  }

  @MainActor
  func testAQuickDragFromAWayToLogAMealScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let (app, way) = openPanel()
    assertADragOpensNothing(from: way, onPanelOf: app) { way.swipeUp() }
    // The last way, which is in view once the panel has been scrolled.
    app.buttons["typeItIn"].tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  /// The panel at the largest text size, where it is taller than the screen, and its first way.
  @MainActor
  private func openPanel() -> (XCUIApplication, XCUIElement) {
    let app = launch(camera: "meal", with: largestText)
    openLog(app)
    return (app, app.buttons["takePhoto"])
  }

  /// `drag` starts on the first way, scrolls the panel and leaves it open, with no camera.
  @MainActor
  private func assertADragOpensNothing(
    from way: XCUIElement, onPanelOf app: XCUIApplication, drag: @MainActor () -> Void
  ) {
    assertOpensNothing(from: way, showing: app.buttons["captureTypeIt"], drag: drag)
    // On the panel however far it is scrolled.
    XCTAssertTrue(app.buttons["typeItIn"].exists, "The panel closed")
  }

  /// A slow drag and a quick one that start on `row` scroll its screen and open nothing, and a
  /// tap then opens it, which `opened` shows.
  @MainActor
  private func assertOnlyATapOpens(
    _ row: XCUIElement, showing opened: XCUIElement, in app: XCUIApplication
  ) {
    let start = row.frame.minY
    assertOpensNothing(from: row, showing: opened) { dragSlowly(row) }
    bringBack(row, to: start, in: app)
    assertOpensNothing(from: row, showing: opened) { row.swipeUp() }
    bringBack(row, to: start, in: app)
    row.tap()
    XCTAssertTrue(opened.waitForExistence(timeout: 10))
  }

  /// `drag` starts on `row`, moves it up and opens nothing.
  @MainActor
  private func assertOpensNothing(
    from row: XCUIElement, showing opened: XCUIElement, drag: @MainActor () -> Void
  ) {
    let before = row.frame.minY
    drag()
    XCTAssertFalse(opened.waitForExistence(timeout: 2), "A drag opened the row")
    XCTAssertLessThan(row.frame.minY, before)
  }

  @MainActor
  private func dragSlowly(_ row: XCUIElement) {
    let middle = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -150)))
  }

  /// Drags the screen down until `row` is where it was, slowly and held at the end so that it
  /// does not coast past.
  @MainActor
  private func bringBack(_ row: XCUIElement, to start: CGFloat, in app: XCUIApplication) {
    for _ in 0..<15 where row.frame.minY < start - 20 {
      // Never so short that it is taken for a tap.
      let distance = min(max(start - row.frame.minY, 30), 128)
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
      from.press(
        forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)),
        withVelocity: .slow, thenHoldForDuration: 0.1)
    }
    XCTAssertEqual(row.frame.minY, start, accuracy: 40)
  }
}
