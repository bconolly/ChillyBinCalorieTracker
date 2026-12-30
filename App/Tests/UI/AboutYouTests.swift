import XCTest

final class AboutYouTests: XCTestCase {
  private let empty = [
    "Age, Choose", "Height, Choose", "Gender, Choose", "Weight now, Choose", "Activity, Choose",
  ]
  /// Made up.
  private let saved = [
    "Age, 40", "Height, 172 cm", "Gender, Female", "Weight now, 82.4 kg",
    "Activity, Mostly on foot",
  ]

  @MainActor
  func testDetailsArePickedSavedAndStillThereAfterRelaunch() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    openGoal(app)
    XCTAssertTrue(app.staticTexts["About you"].waitForExistence(timeout: 30))
    for row in empty {
      XCTAssertTrue(app.buttons[row].firstMatch.exists, row)
    }
    XCTAssertFalse(app.buttons["Continue"].isEnabled)
    try saveProof("s2-about-you-empty")

    try spin(["40"], from: empty[0], to: saved[0], in: app)
    try spin(["172 cm"], from: empty[1], to: saved[1], in: app)
    choose("Female", from: empty[2], to: saved[2], in: app)
    try spin(["82", ".4 kg"], from: empty[3], to: saved[3], in: app, proof: "s2-about-you-weight")
    choose("Mostly on foot", from: empty[4], to: saved[4], in: app)
    try saveProof("s2-about-you")
    app.buttons["Continue"].tap()
    assertSaved(app)

    app.terminate()
    app.launch()
    openGoal(app)
    assertSaved(app)
    XCTAssertFalse(app.staticTexts["About you"].exists)
    try saveProof("s2-about-you-saved")
  }

  @MainActor
  private func openGoal(_ app: XCUIApplication) {
    let tab = app.tabBars.buttons["Goal"]
    XCTAssertTrue(tab.waitForExistence(timeout: 60))
    tab.tap()
  }

  /// Opens a row's wheels, turns each in order and closes them again. `proof` names a
  /// screenshot taken while they are open.
  @MainActor
  private func spin(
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
  private func choose(_ choice: String, from: String, to: String, in app: XCUIApplication) {
    // A menu and its label can both answer to a row's name.
    app.buttons[from].firstMatch.tap()
    XCTAssertTrue(app.buttons[choice].firstMatch.waitForExistence(timeout: 10))
    app.buttons[choice].firstMatch.tap()
    XCTAssertTrue(app.buttons[to].firstMatch.waitForExistence(timeout: 10), to)
  }

  @MainActor
  private func assertSaved(_ app: XCUIApplication) {
    // Gone first, as the form reads the same rows.
    XCTAssertTrue(app.buttons["Continue"].waitForNonExistence(timeout: 30))
    for row in saved {
      XCTAssertTrue(
        app.descendants(matching: .any)[row].firstMatch.waitForExistence(timeout: 10), row)
    }
  }
}
