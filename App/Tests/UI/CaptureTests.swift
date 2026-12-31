import XCTest

/// A simulator has no camera, so what it does is scripted. Each launch uses an empty store of its
/// own.
final class CaptureTests: XCTestCase {
  @MainActor
  func testWithTheCameraRefusedTheFoodCanStillBeTypedIn() throws {
    continueAfterFailure = false
    let app = openScan(camera: "refused")
    let settings = app.buttons["Open Settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Take photo"].exists)
    assertTouchSize(settings.frame.height)
    let typeIt = app.buttons["captureTypeIt"]
    assertTouchSize(typeIt.frame.height)
    XCTAssertLessThanOrEqual(settings.frame.maxY, typeIt.frame.minY)
    try saveProof("s4-capture-refused")
    typeIt.tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
    type("Muesli bar", into: "Name", of: app)
    type("150", into: "Calories", of: app)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 150 calories"], in: app)
  }

  @MainActor
  func testADoubleTapTakesOnePhoto() throws {
    continueAfterFailure = false
    let app = openScan(camera: "photo")
    let take = app.buttons["Take photo"]
    XCTAssertTrue(take.waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Cancel"].exists)
    XCTAssertTrue(app.buttons["captureTypeIt"].isHittable)
    waitUntilEnabled(take)
    try saveProof("s4-capture")
    // The scripted camera ends the app if it is asked twice.
    take.doubleTap()
    // The scripted photo is empty, so reading it ends at once in its own words.
    XCTAssertTrue(
      app.staticTexts["That photo couldn't be read."].waitForExistence(timeout: 30))
    XCTAssertTrue(app.buttons["Retake photo"].exists)
    XCTAssertTrue(app.buttons["captureTypeIt"].exists)
    XCTAssertFalse(take.exists)
    XCTAssertEqual(app.state, .runningForeground)
  }

  @MainActor
  private func openScan(camera: String) -> XCUIApplication {
    let app = launch(camera: camera)
    openLog(app)
    let scan = app.buttons["scanLabel"]
    let photo = app.buttons["takePhoto"]
    assertTouchSize(photo.frame.height)
    XCTAssertLessThanOrEqual(photo.frame.maxY, scan.frame.minY)
    XCTAssertLessThanOrEqual(scan.frame.maxY, app.buttons["searchFoods"].frame.minY)
    scan.tap()
    XCTAssertTrue(app.navigationBars["Log a meal"].waitForExistence(timeout: 10))
    // "Scan a label" opens the camera set to Label, and "Take a photo" is listed above it.
    XCTAssertTrue(app.segmentedControls.buttons["Label"].isSelected)
    XCTAssertFalse(app.segmentedControls.buttons["Food"].isSelected)
    return app
  }
}
