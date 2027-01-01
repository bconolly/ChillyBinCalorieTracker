import XCTest

/// Labels drawn by the app stand in for the camera, and are read by Vision. Every value is made up.
final class LabelFlowTests: XCTestCase {
  @MainActor
  func testAScannedLabelIsCheckedAndSavedAndAnotherAddedToAMeal() throws {
    continueAfterFailure = false
    let app = launch(camera: "label")
    scan(app)
    assertShown(["Total, 1,050 kilojoules", "251 calories"], in: app)
    XCTAssertFalse(app.staticTexts["Check this number"].exists)
    assertTouchSize(app.buttons["More servings"].frame.height)
    assertTouchSize(app.buttons["Fewer servings"].frame.height)
    addHalfAServing(in: app)
    type("Oat bar\n", into: "Name", of: app)
    try saveProof("s4-label-check")
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 376 calories"], in: app)
    assertMeal("Oat bar, 376 calories", in: app)

    openForm(app)
    type("Apple", into: "Name", of: app)
    type("80", into: "Calories", of: app)
    app.buttons["Add another food"].tap()
    let ways = app.buttons["scanLabel"]
    XCTAssertTrue(ways.waitForExistence(timeout: 10))
    try saveProof("s4-your-meal")
    ways.tap()
    takePhoto(app)
    let add = app.buttons["Add to meal"]
    XCTAssertTrue(add.waitForExistence(timeout: 90))
    XCTAssertFalse(app.buttons["Save meal"].exists)
    XCTAssertFalse(app.buttons["Add another food"].exists)
    XCTAssertFalse(element("meal-type", in: app).exists)
    add.tap()
    XCTAssertTrue(app.buttons["Save meal"].waitForExistence(timeout: 10))
    assertShown(["Packaged food, 60 g, 251 calories", "Total, 331 calories"], in: app)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 707 calories"], in: app)
  }

  @MainActor
  func testADoubtfulNumberIsConfirmedOrFixedBeforeItCanBeSaved() throws {
    continueAfterFailure = false
    let app = launch(camera: "doubtful")
    scan(app)
    XCTAssertTrue(app.staticTexts["Check this number"].exists)
    let save = app.buttons["Save meal"]
    XCTAssertFalse(save.isEnabled)
    XCTAssertFalse(app.buttons["Add another food"].isEnabled)
    let right = app.buttons["This number is right"]
    assertTouchSize(right.frame.height)

    // Up from behind the buttons at the foot of the screen.
    app.swipeUp()
    app.buttons["Fix the label number"].tap()
    let done = app.buttons["Done"]
    XCTAssertTrue(done.waitForExistence(timeout: 10))
    app.buttons["Kilojoules"].tap()
    done.tap()
    assertShown(["Enter the kilojoules."], in: app)
    let field = app.textFields["label-number"]
    field.tap()
    field.typeText("1200")
    done.tap()
    XCTAssertTrue(save.waitForExistence(timeout: 10))
    XCTAssertTrue(save.isEnabled)
    XCTAssertFalse(app.staticTexts["Check this number"].exists)
    assertShown(["Total, 1,200 kilojoules"], in: app)
    // A number typed in is no longer said to be read from the label.
    assertShown(["Energy per serving, 1,200 kilojoules, 287 calories"], in: app)
    save.tap()
    assertShown(["Total today, 287 calories"], in: app)

    scan(app)
    XCTAssertFalse(save.isEnabled)
    app.swipeUp()
    right.tap()
    XCTAssertTrue(save.isEnabled)
    XCTAssertFalse(app.staticTexts["Check this number"].exists)
  }

  @MainActor
  func testAFigureTheModelReadIsConfirmedBeforeItIsSaved() throws {
    continueAfterFailure = false
    let app = launch(camera: "unsure")
    scan(app)
    confirmAndSaveTheModelsFigure(in: app)
  }

  @MainActor
  func testALabelPhotographedAsFoodIsCheckedAndSaved() throws {
    continueAfterFailure = false
    let app = launch(camera: "unsure")
    openLog(app)
    app.buttons["takePhoto"].tap()
    takePhoto(app)
    XCTAssertTrue(app.navigationBars["Check the label"].waitForExistence(timeout: 90))
    XCTAssertTrue(app.staticTexts["Check this number"].waitForExistence(timeout: 10))
    assertShown(["Photo of the label"], in: app)
    try saveProof("label-result-from-food")
    confirmAndSaveTheModelsFigure(in: app)
  }

  @MainActor
  func testAPictureWithNoLabelCanBeTakenAgainOrTypedIn() throws {
    continueAfterFailure = false
    let app = launch(camera: "blank")
    openLog(app)
    app.buttons["scanLabel"].tap()
    takePhoto(app)
    let words = app.staticTexts["No energy figure was found on a label in this photo."]
    XCTAssertTrue(words.waitForExistence(timeout: 90))
    let retake = app.buttons["Retake photo"]
    assertTouchSize(retake.frame.height)
    assertTouchSize(app.buttons["captureTypeIt"].frame.height)
    XCTAssertFalse(app.buttons["Save meal"].exists)
    retake.tap()
    takePhoto(app)
    XCTAssertTrue(words.waitForExistence(timeout: 90))
    app.buttons["captureTypeIt"].tap()
    XCTAssertTrue(app.textFields["Name"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testTheCameraSwitchesBetweenFoodAndLabelAndStillReadsALabel() throws {
    continueAfterFailure = false
    let app = launch(camera: "label")
    openLog(app)
    app.buttons["takePhoto"].tap()
    XCTAssertTrue(app.navigationBars["Log a meal"].waitForExistence(timeout: 10))
    let food = app.segmentedControls.buttons["Food"]
    let label = app.segmentedControls.buttons["Label"]
    assertTouchSize(app.segmentedControls.firstMatch.frame.height)
    XCTAssertTrue(food.isSelected)
    assertShown(["Camera view of your meal"], in: app)
    label.tap()
    XCTAssertTrue(label.isSelected)
    assertShown(["Camera view of the label"], in: app)
    food.tap()
    assertShown(["Camera view of your meal"], in: app)
    label.tap()
    takePhoto(app)
    XCTAssertTrue(app.navigationBars["Check the label"].waitForExistence(timeout: 90))
    assertShown(["Total, 1,050 kilojoules", "251 calories"], in: app)
  }

  /// A letter can be lost only now and then, so several names are typed, each just after the
  /// servings change, where the loss has been seen most. Each has a launch of its own, as a second
  /// tap on the box can land on "Save meal" while the keyboard rises.
  @MainActor
  func testANameTypedOnceKeepsEveryLetter() throws {
    continueAfterFailure = false
    for name in ["Oat bar", "Rye bun", "Pea soup", "Fig loaf", "Nut roll"] {
      let app = launch(camera: "label")
      scan(app)
      addHalfAServing(in: app)
      type(name + "\n", into: "Name", of: app)
    }
  }

  /// The script's model reads 1,180 kJ where the reader read 1,050.
  @MainActor
  private func confirmAndSaveTheModelsFigure(in app: XCUIApplication) {
    XCTAssertTrue(app.staticTexts["Check this number"].exists)
    assertShown(["Total, 1,180 kilojoules", "282 calories"], in: app)
    let save = app.buttons["Save meal"]
    XCTAssertFalse(save.isEnabled)
    app.swipeUp()
    app.buttons["This number is right"].tap()
    XCTAssertTrue(save.isEnabled)
    save.tap()
    assertShown(["Total today, 282 calories"], in: app)
  }

  @MainActor
  private func addHalfAServing(in app: XCUIApplication) {
    app.buttons["More servings"].tap()
    assertShown(["Total, 1,575 kilojoules", "376 calories", "Servings, 1.5, 60 g each"], in: app)
  }

  /// From Today to "Check the label" for a meal of its own.
  @MainActor
  private func scan(_ app: XCUIApplication) {
    openLog(app)
    app.buttons["scanLabel"].tap()
    takePhoto(app)
    XCTAssertTrue(app.navigationBars["Check the label"].waitForExistence(timeout: 90))
  }
}
