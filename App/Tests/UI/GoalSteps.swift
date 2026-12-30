import XCTest

/// Steps on the Goal tab that more than one test takes. Every value is made up.
extension XCTestCase {
  /// Starts the app on an empty store of its own and stops at "About you".
  @MainActor
  func launchOnAboutYou() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    openGoal(app)
    assertOnAboutYou(app)
    return app
  }

  /// By the button only the form has, as the way back to it has the same name as its title.
  @MainActor
  func assertOnAboutYou(_ app: XCUIApplication) {
    XCTAssertTrue(app.buttons["See suggestion"].waitForExistence(timeout: 30))
  }

  @MainActor
  func openGoal(_ app: XCUIApplication) {
    let tab = app.tabBars.buttons["Goal"]
    XCTAssertTrue(tab.waitForExistence(timeout: 60))
    tab.tap()
  }

  /// Swipes until `element` can be tapped: on down the screen, then back up, a few times each. A
  /// list builds only the rows near what is in view, so one out of reach may not exist yet.
  @MainActor
  func scroll(to element: XCUIElement, in app: XCUIApplication) {
    _ = element.waitForExistence(timeout: 10)
    for swipe in 0..<10 where !(element.exists && element.isHittable) {
      if swipe < 5 { app.swipeUp() } else { app.swipeDown() }
    }
    XCTAssertTrue(element.exists && element.isHittable, "out of reach: \(element)")
  }

  @MainActor
  func flip(_ name: String, in app: XCUIApplication) {
    let row = app.switches[name]
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    // A tap on the middle of the row misses the switch at its end.
    row.switches.firstMatch.tap()
  }

  /// Picks every choice on an empty "About you". `weight` turns its wheels to `weightRow`, and
  /// `proof` names a screenshot taken while they are open.
  @MainActor
  func fillAboutYou(
    _ app: XCUIApplication, weight: [String], weightRow: String, proof: String? = nil
  ) throws {
    try spin(["40"], from: "Age, Choose", to: "Age, 40", in: app)
    try spin(["172 cm"], from: "Height, Choose", to: "Height, 172 cm", in: app)
    choose("Female", from: "Gender, Choose", to: "Gender, Female", in: app)
    try spin(weight, from: "Weight now, Choose", to: weightRow, in: app, proof: proof)
    choose(
      "Mostly on foot", from: "Activity, Choose", to: "Activity, Mostly on foot", in: app)
  }

  /// Opens a row's wheels, turns each in order and closes them again. `proof` names a
  /// screenshot taken while they are open.
  @MainActor
  func spin(
    _ values: [String], from: String, to: String, in app: XCUIApplication, proof: String? = nil
  ) throws {
    app.buttons[from].tap()
    XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 10))
    for (index, value) in values.enumerated() {
      app.pickerWheels.element(boundBy: index).adjust(toPickerWheelValue: value)
    }
    XCTAssertTrue(app.buttons[to].waitForExistence(timeout: 10), to)
    if let proof { try saveProof(proof) }
    app.buttons[to].tap()
    XCTAssertTrue(app.pickerWheels.firstMatch.waitForNonExistence(timeout: 10))
  }

  @MainActor
  func choose(_ choice: String, from: String, to: String, in app: XCUIApplication) {
    // A menu and its label can both answer to a row's name.
    app.buttons[from].firstMatch.tap()
    XCTAssertTrue(app.buttons[choice].firstMatch.waitForExistence(timeout: 10))
    app.buttons[choice].firstMatch.tap()
    XCTAssertTrue(app.buttons[to].firstMatch.waitForExistence(timeout: 10), to)
  }

  /// Waits for each row or line of text, whatever kind of element holds it.
  @MainActor
  func assertShown(_ labels: [String], in app: XCUIApplication) {
    for label in labels {
      XCTAssertTrue(
        app.descendants(matching: .any)[label].firstMatch.waitForExistence(timeout: 10), label)
    }
  }
}
