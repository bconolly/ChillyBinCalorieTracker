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

  @MainActor
  func flip(_ name: String, in app: XCUIApplication) {
    let row = app.switches[name]
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    // A tap on the middle of the row misses the switch at its end.
    row.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
  }

  /// Fills "About you" for 82 kg and goes on to "Your goal".
  @MainActor
  func reachYourGoal(_ app: XCUIApplication) throws {
    try fillAboutYou(app, weight: ["82"], weightRow: "Weight now, 82 kg")
    app.buttons["See suggestion"].tap()
    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
  }

  /// Saves a goal of 74 kg from an empty "Your goal".
  @MainActor
  func saveFirstGoal(_ app: XCUIApplication) throws {
    try spin(["74"], from: "Goal weight, Choose", to: "Goal weight, 74 kg", in: app)
    app.buttons["Save goal"].tap()
    XCTAssertTrue(app.buttons["Save goal"].waitForNonExistence(timeout: 30))
  }

  /// Records a weight from the Goal tab, on wheels that start at `last` kilograms.
  @MainActor
  func recordWeight(
    _ values: [String], from last: String, in app: XCUIApplication, proof: String? = nil
  ) throws {
    let record = app.buttons["recordWeight"]
    XCTAssertTrue(record.waitForExistence(timeout: 30))
    // On "Your goal" it is below what fills the screen.
    if !record.isHittable { app.swipeUp() }
    record.tap()
    let wheel = app.pickerWheels.firstMatch
    XCTAssertTrue(wheel.waitForExistence(timeout: 10))
    XCTAssertEqual(wheel.value as? String, last)
    // A tap on the row above turns the wheel to it, which is the kilogram below, as a held weight
    // leaves no empty row between them.
    wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .withOffset(CGVector(dx: 0, dy: -32)).tap()
    XCTAssertEqual(wheel.value as? String, Int(last).map { "\($0 - 1)" })
    for (index, value) in values.enumerated() {
      app.pickerWheels.element(boundBy: index).adjust(toPickerWheelValue: value)
    }
    XCTAssertGreaterThanOrEqual(app.buttons["Save"].frame.height, 44)
    if let proof { try saveProof(proof) }
    app.buttons["Save"].tap()
    XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 30))
  }

  /// Leaves the celebration on screen, or the one about to be.
  @MainActor
  func leaveCelebration(by button: String, in app: XCUIApplication) {
    let way = app.buttons[button]
    XCTAssertTrue(way.waitForExistence(timeout: 30), button)
    XCTAssertGreaterThanOrEqual(way.frame.height, 44)
    way.tap()
    XCTAssertTrue(way.waitForNonExistence(timeout: 30))
  }

  /// Picks every choice on an empty "About you". `weight` turns its wheels to `weightRow`, and
  /// `proof` names a screenshot taken while they are open, and `activityProof` one of the open
  /// Activity menu.
  @MainActor
  func fillAboutYou(
    _ app: XCUIApplication, weight: [String], weightRow: String, proof: String? = nil,
    activityProof: String? = nil
  ) throws {
    try spin(["40"], from: "Age, Choose", to: "Age, 40", in: app)
    try spin(["172 cm"], from: "Height, Choose", to: "Height, 172 cm", in: app)
    try choose("Female", from: "Gender, Choose", to: "Gender, Female", in: app)
    try spin(weight, from: "Weight now, Choose", to: weightRow, in: app, proof: proof)
    try choose("Active", from: "Activity, Choose", to: "Activity, Active", in: app) {
      assertActivityDescriptions(app)
      if let activityProof { try saveProof(activityProof) }
    }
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

  /// Each item of the open Activity menu says its name, then what it means.
  @MainActor
  private func assertActivityDescriptions(_ app: XCUIApplication) {
    let items = [
      ("Light", "Mostly sitting"), ("Moderate", "Some walking and standing"),
      ("Active", "Mostly on foot"), ("Very active", "Heavy work or lots of sport"),
    ]
    for (name, description) in items {
      let item = app.buttons.matching(
        NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", name, description)
      ).firstMatch
      XCTAssertTrue(item.waitForExistence(timeout: 10), "\(name): \(description)")
    }
  }

  /// Picks from a row's menu. `whileOpen` looks at the menu before the pick.
  @MainActor
  func choose(
    _ choice: String, from: String, to: String, in app: XCUIApplication,
    whileOpen: @MainActor () throws -> Void = {}
  ) throws {
    // A menu and its label can both answer to a row's name.
    app.buttons[from].firstMatch.tap()
    // An item with a subtitle may answer to both lines, its name first.
    let item = app.buttons.matching(
      NSPredicate(format: "label == %@ OR label BEGINSWITH %@", choice, "\(choice), ")
    ).firstMatch
    XCTAssertTrue(item.waitForExistence(timeout: 10), choice)
    try whileOpen()
    item.tap()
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
