import XCTest

/// A screen scrolls by a drag that starts on one of its rows without pressing the row, which iOS
/// does in a sheet unless stopped. Every value is made up.
final class ScrollTests: XCTestCase {
  private let rice = "Rice, white, cooked, 1 cup, about 299 calories"

  @MainActor
  func testADragFromAFoodOfAPhotoScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let app = openPhotoAtLargestText()
    let food = app.buttons[rice]
    scroll(app, to: food)
    assertOnlyATapOpens(
      food, showing: app.buttons["Done"], above: app.buttons["Save meal"], in: app)
  }

  @MainActor
  func testADragFromPlusChangesNothingAndTheMealsTypeStillOpens() throws {
    continueAfterFailure = false
    let app = openPhotoAtLargestText()
    let more = app.buttons["More Rice, white, cooked"]
    scroll(app, to: more)
    let from = point(on: more, above: app.buttons["Save meal"], in: app)
    let pressed = app.buttons["Rice, white, cooked, 2 cups, about 598 calories"]
    assertOpensNothing(from: more, showing: pressed) { drag(from, by: -45, .slow) }
    XCTAssertTrue(app.buttons[rice].exists)
    scroll(app, to: element("meal-type", in: app))
    _ = try chooseAnotherType(app)
  }

  @MainActor
  func testADragFromASearchResultScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal")
    openSearch(app)
    app.textFields["Search foods"].typeText("bread")
    let food = app.buttons.matching(identifier: "food").element(boundBy: 1)
    XCTAssertTrue(food.waitForExistence(timeout: 30))
    assertOnlyATapOpens(
      food, showing: app.buttons["Save meal"], above: app.buttons["Type it in"], in: app)
  }

  // The panel has a scroll view of its own. It is not dragged back, which could pull it closed,
  // so each drag has a panel just opened.

  @MainActor
  func testASlowDragFromAWayToLogAMealScrollsAndOpensNothing() throws {
    continueAfterFailure = false
    let (app, way) = openPanel()
    let middle = way.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    assertADragOpensNothing(from: way, onPanelOf: app) { drag(middle, by: -150) }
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

  @MainActor
  private func openPhotoAtLargestText() -> XCUIApplication {
    let app = launch(camera: "meal", with: largestText)
    openLog(app)
    app.buttons["takePhoto"].tap()
    takePhoto(app)
    XCTAssertTrue(app.buttons["Save meal"].waitForExistence(timeout: 30))
    return app
  }

  @MainActor
  private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 10))
    for _ in 0..<10 where !element.isHittable {
      app.swipeUp()
    }
  }

  /// A short drag, a slow one and a quick one that start on `row` scroll its screen and open
  /// nothing, and a tap then opens it, which `opened` shows. `foot` is the top of what is pinned
  /// under the rows.
  @MainActor
  private func assertOnlyATapOpens(
    _ row: XCUIElement, showing opened: XCUIElement, above foot: XCUIElement,
    in app: XCUIApplication
  ) {
    let start = row.frame.minY
    let drags: [(CGFloat, XCUIGestureVelocity)] = [(-45, .slow), (-150, .default), (-300, .fast)]
    for (distance, velocity) in drags {
      let from = point(on: row, above: foot, in: app)
      assertOpensNothing(from: row, showing: opened) { drag(from, by: distance, velocity) }
      bringBack(row, to: start, in: app)
    }
    point(on: row, above: foot, in: app).tap()
    XCTAssertTrue(opened.waitForExistence(timeout: 10))
  }

  /// The middle of what shows of `row` between the title bar and `foot`, so that a drag from
  /// there starts on the row and on nothing that lies over it.
  @MainActor
  private func point(
    on row: XCUIElement, above foot: XCUIElement, in app: XCUIApplication
  ) -> XCUICoordinate {
    let top = max(row.frame.minY, app.navigationBars.firstMatch.frame.maxY)
    // Clear of the space over the foot's first control too.
    let bottom = min(row.frame.maxY, foot.frame.minY - 16)
    XCTAssertLessThan(top, bottom, "None of the row is clear to drag from")
    return app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
      .withOffset(CGVector(dx: row.frame.midX, dy: (top + bottom) / 2))
  }

  /// A quick drag is let go of while still moving, so that the screen coasts.
  @MainActor
  private func drag(
    _ from: XCUICoordinate, by distance: CGFloat, _ velocity: XCUIGestureVelocity = .default
  ) {
    // No further than the top of the screen.
    let dy = max(distance, 1 - from.screenPoint.y)
    from.press(
      forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)),
      withVelocity: velocity, thenHoldForDuration: velocity == .fast ? 0 : 0.1)
  }

  /// `drag` starts on `row`, moves it up and opens nothing.
  @MainActor
  private func assertOpensNothing(
    from row: XCUIElement, showing opened: XCUIElement, drag: @MainActor () -> Void
  ) {
    let before = row.frame.minY
    drag()
    XCTAssertFalse(opened.waitForExistence(timeout: 2), "A drag pressed what it started on")
    XCTAssertLessThan(row.frame.minY, before)
  }

  /// Drags the screen down until `row` is where it was, slowly and held at the end so that it
  /// does not coast past.
  @MainActor
  private func bringBack(_ row: XCUIElement, to start: CGFloat, in app: XCUIApplication) {
    for _ in 0..<15 where row.frame.minY < start - 20 {
      // Never so short that it is taken for a tap.
      let distance = min(max(start - row.frame.minY, 30), 128)
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
      drag(from, by: distance, .slow)
    }
    XCTAssertEqual(row.frame.minY, start, accuracy: 40)
  }
}
