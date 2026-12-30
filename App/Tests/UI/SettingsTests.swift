import XCTest

final class SettingsTests: XCTestCase {
  @MainActor
  func testTheGearOnBothTabsOpensSettingsAndDoneReturnsThere() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    assertTheTabHasNoSwitches(app)
    try reachYourGoal(app)
    assertTheTabHasNoSwitches(app)
    // The gear shares the top row with the way back, as high as on other screens.
    XCTAssertEqual(
      app.buttons["Settings"].frame.midY, app.buttons["About you"].frame.midY, accuracy: 2)
    try saveFirstGoal(app)
    assertTheTabHasNoSwitches(app)
    assertShown(["Your details"], in: app)
    try saveProof("s8-goal")

    openToday(app)
    logMeal("Porridge", "420", in: "Calories", of: app)
    assertShown(["Total today, 420 of 2,250 calories"], in: app)
    try saveProof("s8-today")

    openSettings(app)
    XCTAssertTrue(app.navigationBars["Settings"].exists)
    assertShown(
      ["Energy", "Privacy", "Asks for Face ID or your passcode when you open the app."], in: app)
    XCTAssertEqual(app.switches["Require Face ID"].value as? String, "0")
    try saveProof("s8-settings")
    flip("Show energy in kJ", in: app)
    closeSettings(app)
    XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
    assertShown(["Total today, 1,757 of 9,414 kilojoules"], in: app)

    openGoal(app)
    openSettings(app)
    XCTAssertEqual(app.switches["Show energy in kJ"].value as? String, "1")
    closeSettings(app)
    XCTAssertTrue(app.tabBars.buttons["Goal"].isSelected)
    assertShown(["Daily energy, 9,414 kilojoules"], in: app)
  }

  /// The gear is there, and the switches are only behind it.
  @MainActor
  private func assertTheTabHasNoSwitches(_ app: XCUIApplication) {
    XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 30))
    XCTAssertEqual(app.switches.count, 0)
  }
}
