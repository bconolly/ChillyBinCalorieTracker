import XCTest

final class WeighInTests: XCTestCase {
  @MainActor
  func testAWeightIsRecordedShownAndKept() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    // With no details saved there is nothing to record against.
    XCTAssertFalse(app.buttons["recordWeight"].exists)
    try fillAboutYou(app, weight: ["82"], weightRow: "Weight now, 82 kg")
    app.buttons["See suggestion"].tap()
    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    try spin(["74"], from: "Goal weight, Choose", to: "Goal weight, 74 kg", in: app)
    app.buttons["Save goal"].tap()
    XCTAssertTrue(app.buttons["Save goal"].waitForNonExistence(timeout: 30))

    XCTAssertGreaterThanOrEqual(app.buttons["recordWeight"].frame.height, 44)
    try record(["80"], in: app, proof: "s3-record-weight")
    let shown = [weightRow("80 kg"), "To go, 6 kg to lose"]
    assertShown(shown, in: app)
    try saveProof("s3-goal-after")
    app.terminate()
    app.launch()
    openGoal(app)
    assertShown(shown, in: app)
  }

  @MainActor
  func testAWeightIsRecordedWithNoGoal() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    try fillAboutYou(app, weight: ["82"], weightRow: "Weight now, 82 kg")
    app.buttons["See suggestion"].tap()
    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    assertShown([weightRow("82 kg")], in: app)

    try record(["82", ".5 kg"], in: app)
    assertShown([weightRow("82.5 kg")], in: app)
    // The form opened afterwards has the new weight.
    app.buttons["About you"].tap()
    assertShown(["Weight now, 82.5 kg"], in: app)
  }

  /// Records a weight from the Goal tab. The wheels start at the last one.
  @MainActor
  private func record(_ values: [String], in app: XCUIApplication, proof: String? = nil) throws {
    app.buttons["recordWeight"].tap()
    let wheel = app.pickerWheels.firstMatch
    XCTAssertTrue(wheel.waitForExistence(timeout: 10))
    XCTAssertEqual(wheel.value as? String, "82")
    for (index, value) in values.enumerated() {
      app.pickerWheels.element(boundBy: index).adjust(toPickerWheelValue: value)
    }
    XCTAssertGreaterThanOrEqual(app.buttons["Save"].frame.height, 44)
    if let proof { try saveProof(proof) }
    app.buttons["Save"].tap()
    XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 30))
  }

  /// The weight row as it is read out, recorded today.
  private func weightRow(_ weight: String) -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "dd/MM/yyyy"
    return "Weight now, \(weight), Last recorded \(format.string(from: Date()))"
  }
}
