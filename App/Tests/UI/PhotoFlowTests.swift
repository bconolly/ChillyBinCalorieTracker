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

  /// Looked for at once, as the app gives up on the shot after ten seconds.
  @MainActor
  func testUntilTheShotIsCapturedThePersonIsToldToHoldStill() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "holdStill")
    XCTAssertTrue(app.staticTexts["Hold still"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Take photo"].isEnabled)
    // There while the camera is shown, so that its absence below says something.
    XCTAssertTrue(finder("Camera view of your meal", in: app).exists)
    try saveProof("fix4-hold-still")
  }

  /// The words are looked for first, as the app gives up on the file after twenty seconds.
  @MainActor
  func testOnceTheShotIsCapturedThePhotoIsSaidToBeChecked() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "finishing")
    XCTAssertTrue(app.staticTexts["Checking photo"].waitForExistence(timeout: 5))
    try saveProof("fix4-photo-finishing")
    assertShown(["This can take a moment."], in: app)
    XCTAssertTrue(app.navigationBars["Check your meal"].exists)
    XCTAssertFalse(app.buttons["Take photo"].exists)
    XCTAssertFalse(app.buttons["captureTypeIt"].exists)
    XCTAssertFalse(finder("Camera view of your meal", in: app).exists)
  }

  @MainActor
  func testOnceTheShotIsCapturedTheLabelIsSaidToBeRead() throws {
    continueAfterFailure = false
    let app = launch(camera: "finishing")
    openLog(app)
    app.buttons["scanLabel"].tap()
    takePhoto(app)
    XCTAssertTrue(app.staticTexts["Reading the label"].waitForExistence(timeout: 5))
    try saveProof("fix4-label-finishing")
    assertShown(["This can take a moment."], in: app)
    XCTAssertTrue(app.buttons["captureTypeIt"].exists)
    XCTAssertFalse(app.buttons["Take photo"].exists)
    XCTAssertFalse(finder("Camera view of the label", in: app).exists)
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
  func testALabelPhotographedAsFoodWithNoFigureIsRetakenAsFood() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "noFigure")
    let words = app.staticTexts["No energy figure was found on a label in this photo."]
    XCTAssertTrue(words.waitForExistence(timeout: 90))
    XCTAssertFalse(app.staticTexts["Food not recognised"].exists)
    app.buttons["Retake photo"].tap()
    let food = app.segmentedControls.buttons["Food"]
    XCTAssertTrue(food.waitForExistence(timeout: 10))
    XCTAssertTrue(food.isSelected)
    assertShown(["Camera view of your meal"], in: app)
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
    // The meal's type is all above the line pinned over the button.
    let words = app.staticTexts["Choose a food for House sauce, or remove it."]
    XCTAssertLessThanOrEqual(element("meal-type", in: app).frame.maxY, words.frame.minY)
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
  func testAFoodIsGivenAnotherServeOrWeight() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "meal")
    let cup = "Rice, white, cooked, 1 cup, about 299 calories"
    openFood(cup, in: app)
    assertShown(["Serve size", "Choose a different food", "Remove from meal"], in: app)
    XCTAssertFalse(element("meal-type", in: app).exists)
    let done = app.buttons["Done"]
    for button in [done, app.buttons["Choose a different food"], app.buttons["Remove from meal"]] {
      assertTouchSize(button.frame.height)
    }
    try saveProof("photo-food")
    app.buttons["1 tablespoon (20 mL), 15.2 g"].tap()
    done.tap()
    let spoon = "Rice, white, cooked, 1 tbsp, about 24 calories"
    assertShown([spoon], in: app)
    assertTotal("About 355 calories", in: app)
    openFood(spoon, in: app)
    app.buttons["Grams"].tap()
    let weight = app.textFields["Weight in grams"]
    XCTAssertTrue(weight.waitForExistence(timeout: 10))
    weight.typeText("200")
    done.tap()
    let weighed = "Rice, white, cooked, 200 g, about 315 calories"
    assertShown([weighed], in: app)
    assertTotal("About 646 calories", in: app)
    // Going back changes nothing.
    openFood(weighed, in: app)
    XCTAssertEqual(weight.value as? String, "200")
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    app.buttons["Grams"].tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
    app.buttons["1 cup (250 mL), 190 g"].tap()
    app.navigationBars.buttons["Check your meal"].tap()
    assertShown([weighed], in: app)
    assertTotal("About 646 calories", in: app)
  }

  @MainActor
  func testADifferentFoodIsChosenForARow() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "meal")
    openFood("Rice, white, cooked, 1 cup, about 299 calories", in: app)
    app.buttons["Choose a different food"].tap()
    try chooseSatay(insteadOf: "Rice", in: app)
    assertShown(["Sauce, satay, 1 tbsp, about 60 calories"], in: app)
    assertTotal("About 391 calories", in: app)
  }

  @MainActor
  func testAFoodIsChosenForOneNotInTheList() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "unknown")
    let choose = app.buttons["Choose a food for House sauce"]
    XCTAssertTrue(choose.waitForExistence(timeout: 30))
    assertTouchSize(choose.frame.height)
    openFood("House sauce, not in the food list", in: app)
    XCTAssertTrue(app.buttons["Choose a food"].waitForExistence(timeout: 10))
    assertShown(["House sauce", "Not in the food list", "Remove from meal"], in: app)
    XCTAssertFalse(app.buttons["Done"].exists)
    try saveProof("photo-food-unknown")
    app.navigationBars.buttons["Check your meal"].tap()
    XCTAssertTrue(choose.waitForExistence(timeout: 10))
    choose.tap()
    try chooseSatay(insteadOf: "House sauce", proof: "photo-choose", in: app)
    assertTotal("About 619 calories", in: app)
    let save = app.buttons["Save meal"]
    waitUntilEnabled(save)
    save.tap()
    assertShown(["Total today, 619 calories"], in: app)
  }

  @MainActor
  func testAFoodNotInTheListIsRemovedAndTheRestSaved() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "unknown")
    openFood("House sauce, not in the food list", in: app)
    app.buttons["Remove from meal"].tap()
    let save = app.buttons["Save meal"]
    XCTAssertTrue(save.waitForExistence(timeout: 10))
    waitUntilEnabled(save)
    XCTAssertFalse(app.buttons["Choose a food for House sauce"].exists)
    assertTotal("About 559 calories", in: app)
    save.tap()
    assertShown(["Total today, 559 calories"], in: app)
  }

  @MainActor
  func testRemovingEveryFoodLeavesNothingToCheck() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "meal")
    for name in ["Chicken", "Rice", "Broccoli", "Dressing"] {
      let food = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), "))
        .firstMatch
      XCTAssertTrue(food.waitForExistence(timeout: 30), name)
      assertTouchSize(food.frame.height)
      food.tap()
      let remove = app.buttons["Remove from meal"]
      XCTAssertTrue(remove.waitForExistence(timeout: 10))
      // A food given by weight has no number pad over the screen.
      XCTAssertFalse(app.keyboards.firstMatch.exists, name)
      XCTAssertTrue(remove.isHittable, name)
      if name == "Chicken" {
        let grams = app.buttons["Grams"]
        XCTAssertTrue(grams.isHittable)
        XCTAssertLessThanOrEqual(
          grams.frame.maxY, app.textFields["Weight in grams"].frame.minY)
      }
      remove.tap()
    }
    XCTAssertTrue(app.staticTexts["No foods left"].waitForExistence(timeout: 10))
    assertShown(["Type in what you ate, or take another photo."], in: app)
    XCTAssertTrue(app.buttons["captureTypeIt"].exists)
    XCTAssertTrue(app.buttons["Retake photo"].exists)
    XCTAssertFalse(app.buttons["Save meal"].exists)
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
  func testAFoodNamedByItsKindIsChangedInOneTap() throws {
    continueAfterFailure = false
    let app = try openPhoto(camera: "vague")
    let quiche = otherChoice("Quiche", for: Self.cheesecakeName, in: app)
    XCTAssertTrue(quiche.waitForExistence(timeout: 30))
    assertShown([Self.cheesecakeRow, "Or is it"], in: app)
    assertTotal("About 480 calories", in: app)
    let tart = otherChoice("Custard tart", for: Self.cheesecakeName, in: app)
    for pill in [quiche, tart] {
      assertTouchSize(pill.frame.height)
      assertTouchSize(pill.frame.width)
    }
    XCTAssertFalse(quiche.frame.intersects(tart.frame))
    // One food, "Add another food" and the meal's type fit without scrolling.
    XCTAssertTrue(app.buttons["Add another food"].isHittable)
    XCTAssertTrue(element("meal-type", in: app).isHittable)
    try saveProof("s11-photo-result-choices")
    quiche.tap()
    assertShown(["Quiche, lorraine, 1 quiche, individual, about 474 calories"], in: app)
    assertTotal("About 474 calories", in: app)
    XCTAssertTrue(otherChoice("Cheesecake", for: "Quiche, lorraine", in: app).exists)
    XCTAssertTrue(otherChoice("Custard tart", for: "Quiche, lorraine", in: app).exists)
    XCTAssertEqual(otherChoices(in: app).count, 2)
    app.buttons["Save meal"].tap()
    assertShown(["Total today, 474 calories"], in: app)
    assertMeal("474 calories", in: app)
    // A food chosen by hand that is none of them takes the choices away.
    openLog(app)
    app.buttons["takePhoto"].tap()
    takePhoto(app)
    openFood(Self.cheesecakeRow, in: app)
    app.buttons["Choose a different food"].tap()
    try chooseSatay(insteadOf: "Cake", in: app)
    assertShown(["Sauce, satay, 1 tbsp, about 60 calories"], in: app)
    XCTAssertFalse(app.staticTexts["Or is it"].exists)
    XCTAssertEqual(otherChoices(in: app).count, 0)
  }

  @MainActor
  func testTheOtherChoicesWrapAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = launch(camera: "vague", with: largestText)
    openLog(app)
    app.buttons["takePhoto"].tap()
    takePhoto(app)
    let quiche = otherChoice("Quiche", for: Self.cheesecakeName, in: app)
    let tart = otherChoice("Custard tart", for: Self.cheesecakeName, in: app)
    XCTAssertTrue(quiche.waitForExistence(timeout: 30))
    for _ in 0..<10 where !tart.isHittable {
      app.swipeUp()
    }
    XCTAssertTrue(tart.isHittable)
    try saveProof("s11-photo-result-choices-large")
    let plus = app.buttons["More \(Self.cheesecakeName)"]
    let another = app.buttons["Add another food"]
    for pill in [quiche, tart] {
      assertTouchSize(pill.frame.height)
      assertTouchSize(pill.frame.width)
      XCTAssertGreaterThanOrEqual(pill.frame.minX, 0)
      XCTAssertLessThanOrEqual(pill.frame.maxX, app.frame.width)
      // Below the food's own row and above what follows it.
      XCTAssertLessThanOrEqual(plus.frame.maxY, pill.frame.minY)
      XCTAssertLessThanOrEqual(pill.frame.maxY, another.frame.minY)
    }
    XCTAssertFalse(quiche.frame.intersects(tart.frame))
  }

  @MainActor
  func testTheCameraAndResultCanBeUsedAtTheLargestTextSize() throws {
    continueAfterFailure = false
    let app = launch(camera: "meal", with: largestText)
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
    let name = "Rice, white, cooked, 1 cup, about 299 calories"
    // Its plus is lower in the row than its name, which may now be behind the title bar.
    let food = app.buttons[name]
    dragBelowTitleBar(food, in: app)
    openFood(name, in: app)
    XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Done"].isHittable)
  }

  /// The food list's name for the first choice of the scripted cake, and its row.
  private static let cheesecakeName = "Cake, cheesecake, biscuit base, plain"
  private static let cheesecakeRow = "\(cheesecakeName), 1 slice, about 480 calories"

  /// The button under a food that makes it another of its choices.
  @MainActor
  private func otherChoice(
    _ choice: String, for food: String, in app: XCUIApplication
  ) -> XCUIElement {
    app.buttons["Change \(food) to \(choice)"]
  }

  @MainActor
  private func otherChoices(in app: XCUIApplication) -> XCUIElementQuery {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Change "))
  }

  /// Opens a food of the photo by its name, which says the words of its row.
  @MainActor
  private func openFood(_ said: String, in app: XCUIApplication) {
    let food = app.buttons[said]
    XCTAssertTrue(food.waitForExistence(timeout: 30), said)
    assertTouchSize(food.frame.height)
    food.tap()
  }

  /// On "Choose a food", which starts with what was seen, and ends back on the meal.
  @MainActor
  private func chooseSatay(
    insteadOf seen: String, proof: String? = nil, in app: XCUIApplication
  ) throws {
    XCTAssertTrue(app.navigationBars["Choose a food"].waitForExistence(timeout: 10))
    let search = app.textFields["Search foods"]
    XCTAssertEqual(search.value as? String, seen)
    XCTAssertFalse(app.buttons["Type it in"].exists)
    XCTAssertFalse(app.staticTexts["Recent"].exists)
    app.buttons["Clear search"].tap()
    search.typeText("satay sauce")
    let first = app.buttons.matching(identifier: "food").firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 30))
    XCTAssertTrue(first.label.hasPrefix("Sauce, satay, "), first.label)
    assertTouchSize(first.frame.height)
    if let proof { try saveProof(proof) }
    first.tap()
    XCTAssertTrue(app.navigationBars["Check your meal"].waitForExistence(timeout: 10))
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
  private func finder(_ words: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)[words].firstMatch
  }

  @MainActor
  private func assertTotal(_ said: String, in app: XCUIApplication) {
    assertShown(["\(said). An estimate from your photo. Change any portion."], in: app)
  }
}
