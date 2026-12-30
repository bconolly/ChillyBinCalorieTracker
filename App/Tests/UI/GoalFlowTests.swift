import XCTest

final class GoalFlowTests: XCTestCase {
  private let refused =
    "The app can't set this goal weight for your height. Please talk to a doctor."
  private let goal = ["Goal weight, 74 kg", "To go, 8 kg to lose", "Daily target, 2,000 Cal"]

  @MainActor
  func testAGoalIsSetKeptAndCheckedAgainWhenDetailsChange() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", UUID().uuidString]
    app.launch()
    openGoal(app)
    XCTAssertTrue(app.staticTexts["About you"].waitForExistence(timeout: 30))
    try fillAboutYou(app, weight: ["82"], weightRow: "Weight now, 82 kg")
    app.buttons["See suggestion"].tap()

    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    assertShown(
      ["Pregnant, breastfeeding or have a health condition? See your doctor first."], in: app)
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
    app.buttons["Change your details"].tap()
    try spin(["230 cm"], from: "Height, 172 cm", to: "Height, 230 cm", in: app)
    app.buttons["Save"].tap()
    assertShown(
      ["\(refused) Then choose a new goal weight.", "Daily target, 2,000 Cal", "Height, 230 cm"],
      in: app)
    XCTAssertTrue(app.buttons["Choose a new goal weight"].exists)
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
    try saveProof("s2-goal-refused")
    wheel.adjust(toPickerWheelValue: "74")
    assertShown(["8 kg to lose"], in: app)
    app.buttons["Goal weight, 74 kg"].tap()
    XCTAssertTrue(wheel.waitForNonExistence(timeout: 10))
  }

  /// The suggestion, stepped, then typed below the lowest target and typed again.
  @MainActor
  private func setTarget(_ app: XCUIApplication) throws {
    assertShown(["Suggested daily target", "Daily target, 2,250 Cal"], in: app)
    app.buttons["Lower target by 50 Cal"].tap()
    assertShown(["Daily target, 2,200 Cal"], in: app)
    type("1100", over: "Daily target, 2,200 Cal", in: app)
    assertShown(
      ["Daily target, 1,100 Cal", "The lowest target the app can save is 1,200 Cal."], in: app)
    XCTAssertFalse(app.buttons["Save goal"].isEnabled)
    type("2000", over: "Daily target, 1,100 Cal", in: app)
    assertShown(["Daily target, 2,000 Cal"], in: app)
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
