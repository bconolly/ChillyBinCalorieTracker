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
    XCTAssertFalse(app.buttons["See suggestion"].isEnabled)
    try saveProof("s2-about-you-empty")

    try fillAboutYou(
      app, weight: ["82", ".4 kg"], weightRow: saved[3], proof: "s2-about-you-weight")
    try saveProof("s2-about-you")
    app.buttons["See suggestion"].tap()
    assertSaved(app)

    app.terminate()
    app.launch()
    openGoal(app)
    assertSaved(app)
    try saveProof("s2-about-you-saved")
  }

  /// With no goal yet, saved details lead to the goal screen, and are shown again from there.
  @MainActor
  private func assertSaved(_ app: XCUIApplication) {
    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    XCTAssertFalse(app.staticTexts["About you"].exists)
    app.buttons["About you"].tap()
    XCTAssertTrue(app.staticTexts["About you"].waitForExistence(timeout: 10))
    assertShown(saved, in: app)
  }
}
