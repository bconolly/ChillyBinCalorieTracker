import XCTest

/// A plate drawn by the app stands in for the camera, and a script for the model. The foods are
/// matched to the real food list. Every value is made up.
final class PhotoFlowTests: XCTestCase {
  @MainActor
  func testAPhotoIsSavedInFourTapsFromToday() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal")
    let log = app.buttons["Log a meal"]
    XCTAssertTrue(log.waitForExistence(timeout: 60))
    var taps = 0
    func tap(_ element: XCUIElement) {
      XCTAssertTrue(element.waitForExistence(timeout: 30))
      waitUntilEnabled(element)
      element.tap()
      taps += 1
    }
    tap(log)
    tap(app.buttons["takePhoto"])
    tap(app.buttons["Take photo"])
    tap(app.buttons["Save meal"])
    XCTAssertEqual(taps, 4)
    assertShown(["Total today, 630 calories"], in: app)
    assertMeal("630 calories", in: app)
  }

  @MainActor
  func testPortionsAreChangedAndNothingIsStoredBeforeSaveMeal() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "meal", proof: "food-camera")
    let save = app.buttons["Save meal"]
    XCTAssertTrue(save.waitForExistence(timeout: 30))
    assertTotal("About 630 calories", in: app)
    // Four foods, "Add another food" and the meal's type fit without scrolling.
    XCTAssertTrue(element("meal-type", in: app).isHittable)
    assertShown(
      [
        "Rice, white, cooked, 1 cup, about 299 calories",
        "Dressing, creamy, regular fat, 20 g, about 71 calories",
      ], in: app)
    try saveProof("photo-result")
    let more = app.buttons["More Rice, white, cooked"]
    let less = app.buttons["Less Rice, white, cooked"]
    assertTouchSize(more.frame.height)
    assertTouchSize(less.frame.height)
    assertTouchSize(save.frame.height)
    XCTAssertFalse(less.isEnabled)
    more.tap()
    assertShown(["Rice, white, cooked, 2 cups, about 598 calories"], in: app)
    assertTotal("About 929 calories", in: app)
    less.tap()
    assertShown(["Rice, white, cooked, 1 cup, about 299 calories"], in: app)
    assertTotal("About 630 calories", in: app)
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 10))
    XCTAssertEqual(mealRows("630 calories", in: app).count, 0)
  }

  @MainActor
  func testWhileThePhotoIsCheckedItCannotBeSaved() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "checking")
    XCTAssertTrue(app.staticTexts["Checking photo"].waitForExistence(timeout: 30))
    assertShown(["This can take a moment."], in: app)
    XCTAssertTrue(app.navigationBars["Check your meal"].exists)
    XCTAssertFalse(app.buttons["Save meal"].isEnabled)
    XCTAssertFalse(app.buttons["captureTypeIt"].exists)
    try saveProof("photo-result-loading")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testAPhotoWithNoFoodCanBeTakenAgainOrTypedIn() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "noFood")
    let words = app.staticTexts["Food not recognised"]
    XCTAssertTrue(words.waitForExistence(timeout: 30))
    assertShown(["Type in what you ate, or take another photo."], in: app)
    let typeIt = app.buttons["captureTypeIt"]
    let retake = app.buttons["Retake photo"]
    assertTouchSize(typeIt.frame.height)
    assertTouchSize(retake.frame.height)
    XCTAssertLessThanOrEqual(typeIt.frame.maxY, retake.frame.minY)
    XCTAssertFalse(app.buttons["Save meal"].exists)
    try saveProof("photo-result-error")
    retake.tap()
    XCTAssertTrue(app.segmentedControls.buttons["Food"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.segmentedControls.buttons["Food"].isSelected)
    takePhoto(app)
    XCTAssertTrue(words.waitForExistence(timeout: 30))
    typeIt.tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testAFoodNotInTheListStopsTheMealBeingSaved() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "unknown")
    let save = app.buttons["Save meal"]
    XCTAssertTrue(save.waitForExistence(timeout: 30))
    assertShown(
      ["House sauce, not in the food list", "Choose a food for House sauce, or remove it."],
      in: app)
    assertTotal("About 559 calories", in: app)
    XCTAssertFalse(save.isEnabled)
    XCTAssertFalse(app.buttons["More House sauce"].exists)
    try saveProof("photo-result-unknown")
    let another = app.buttons["Add another food"]
    if !another.isHittable { app.swipeUp() }
    assertTouchSize(another.frame.height)
    another.tap()
    // Still here, with nothing listed.
    XCTAssertTrue(save.exists)
    XCTAssertFalse(app.buttons["takePhoto"].exists)
  }

  @MainActor
  func testAPhotoTakenFromYourMealAddsItsFoodsToIt() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal")
    openForm(app)
    type("Apple", into: "Name", of: app)
    type("80", into: "Calories", of: app)
    app.buttons["Add another food"].tap()
    let photo = app.buttons["takePhoto"]
    XCTAssertTrue(photo.waitForExistence(timeout: 10))
    assertTouchSize(photo.frame.height)
    photo.tap()
    takePhoto(app)
    let add = app.buttons["Add to meal"]
    XCTAssertTrue(add.waitForExistence(timeout: 30))
    XCTAssertFalse(app.buttons["Save meal"].exists)
    XCTAssertFalse(app.buttons["Add another food"].exists)
    XCTAssertFalse(element("meal-type", in: app).exists)
    add.tap()
    XCTAssertTrue(app.buttons["Save meal"].waitForExistence(timeout: 10))
    assertShown(
      ["Rice, white, cooked, 1 cup (250 mL), 190 g, 299 calories", "Total, 710 calories"], in: app)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 710 calories"], in: app)
  }

  @MainActor
  func testAnotherFoodIsAddedInYourMeal() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "meal")
    let another = app.buttons["Add another food"]
    XCTAssertTrue(another.waitForExistence(timeout: 30))
    if !another.isHittable { app.swipeUp() }
    assertTouchSize(element("meal-type", in: app).frame.height)
    another.tap()
    XCTAssertTrue(app.navigationBars["Your meal"].waitForExistence(timeout: 10))
    assertShown(["Total, 630 calories"], in: app)
  }

  @MainActor
  func testTheCameraAndResultCanBeUsedAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = launch(
      camera: "meal",
      with: [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
      ])
    openLog(app)
    app.buttons["takePhoto"].tap()
    let take = app.buttons["Take photo"]
    XCTAssertTrue(take.waitForExistence(timeout: 10))
    waitUntilEnabled(take)
    XCTAssertTrue(take.isHittable)
    XCTAssertTrue(app.buttons["captureTypeIt"].isHittable)
    try saveProof("food-camera-large")
    take.tap()
    let save = app.buttons["Save meal"]
    XCTAssertTrue(save.waitForExistence(timeout: 30))
    XCTAssertTrue(save.isHittable)
    assertTotal("About 630 calories", in: app)
    try saveProof("photo-result-large")
    let more = app.buttons["More Rice, white, cooked"]
    for _ in 0..<10 where !more.isHittable {
      app.swipeUp()
    }
    XCTAssertTrue(more.isHittable)
  }

  /// From Today to the photo of a meal, just taken. With `proof`, the panel of ways and the camera
  /// are saved on the way, the camera under that name.
  @MainActor
  private func openPhoto(camera: String, proof: String? = nil) throws -> XCUIApplication {
    let app = launch(camera: camera)
    openLog(app)
    if proof != nil { try saveProof("log-a-meal") }
    app.buttons["takePhoto"].tap()
    XCTAssertTrue(app.navigationBars["Log a meal"].waitForExistence(timeout: 10))
    if let proof {
      waitUntilEnabled(app.buttons["Take photo"])
      try saveProof(proof)
    }
    takePhoto(app)
    return app
  }

  @MainActor
  private func assertTotal(_ said: String, in app: XCUIApplication) {
    assertShown(["\(said). An estimate from your photo. Change any portion."], in: app)
  }
}
