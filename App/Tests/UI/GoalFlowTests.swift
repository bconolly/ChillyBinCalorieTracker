import XCTest

final class GoalFlowTests: XCTestCase {
  private let refused =
    "The app can't set this goal weight for your height. Please talk to a doctor."
  private let doctorNote =
    "Pregnant, breastfeeding or have a health condition? See your doctor first."
  private let goal = ["Goal weight, 74 kg", "To go, 8 kg to lose", "Daily energy, 2,000 calories"]

  @MainActor
  func testAGoalIsSetKeptAndCheckedAgainWhenDetailsChange() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    try fillAboutYou(app, weight: ["82"], weightRow: "Weight now, 82 kg")
    app.buttons["See suggestion"].tap()

    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    assertShown([doctorNote], in: app)
    XCTAssertFalse(app.buttons["Save goal"].isEnabled)
    try pickGoal(app)
    try setTarget(app)
    app.buttons["Save goal"].tap()

    // Gone first, as the goal screen reads some of the same.
    XCTAssertTrue(app.buttons["Save goal"].waitForNonExistence(timeout: 30))
    assertShown(goal, in: app)
    try saveProof("s2-goal-saved")
    app.terminate()
    app.launch()
    openGoal(app)
    assertShown(goal, in: app)

    // A height that puts the goal below the range is saved, and the goal tab says so.
    // The whole tab is on the screen, so its last row can be tapped where it is.
    XCTAssertTrue(app.buttons["Your details"].isHittable)
    app.buttons["Your details"].tap()
    try spin(["230 cm"], from: "Height, 172 cm", to: "Height, 230 cm", in: app)
    app.buttons["Save"].tap()
    XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 30))
    assertShown(
      [
        "\(refused) Then choose a new goal weight.", "Daily energy, 2,000 calories",
        "Choose a new goal weight",
      ],
      in: app)
    app.buttons["Your details"].tap()
    assertShown(["Height, 230 cm"], in: app)
  }

  /// A weight that is refused first, then one that is not.
  @MainActor
  private func pickGoal(_ app: XCUIApplication) throws {
    app.buttons["Goal weight, Choose"].tap()
    let wheel = app.pickerWheels.firstMatch
    XCTAssertTrue(wheel.waitForExistence(timeout: 10))
    wheel.adjust(toPickerWheelValue: "50")
    assertShown([refused], in: app)
    XCTAssertFalse(app.buttons["Save goal"].isEnabled)
    // With the wheels open nothing is cut short to fit: the note keeps its lines and the wheels
    // their height.
    XCTAssertGreaterThan(app.staticTexts[doctorNote].frame.height, 30)
    XCTAssertGreaterThan(wheel.frame.height, 120)
    try saveProof("s2-goal-refused")
    wheel.adjust(toPickerWheelValue: "74")
    assertShown(["8 kg to lose"], in: app)
    app.buttons["Goal weight, 74 kg"].tap()
    XCTAssertTrue(wheel.waitForNonExistence(timeout: 10))
  }

  /// The suggestion, stepped, then typed below the lowest target and typed again.
  @MainActor
  private func setTarget(_ app: XCUIApplication) throws {
    assertShown(["Suggested daily energy", "Daily energy, 2,250 calories"], in: app)
    app.buttons["Lower daily energy by 50 calories"].tap()
    assertShown(["Daily energy, 2,200 calories"], in: app)
    type("1100", over: "Daily energy, 2,200 calories", in: app)
    assertShown(
      ["Daily energy, 1,100 calories", "The lowest daily energy the app can save is 1,200 Cal."],
      in: app
    )
    XCTAssertFalse(app.buttons["Save goal"].isEnabled)
    type("2000", over: "Daily energy, 1,100 calories", in: app)
    assertShown(["Daily energy, 2,000 calories"], in: app)
    XCTAssertTrue(app.buttons["Save goal"].isEnabled)
    try saveProof("s2-goal")
  }

  @MainActor
  private func type(_ figure: String, over row: String, in app: XCUIApplication) {
    app.buttons[row].tap()
    let field = app.alerts.textFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 10))
    field.tap()
    field.typeText(figure)
    app.alerts.buttons["OK"].tap()
  }
}
