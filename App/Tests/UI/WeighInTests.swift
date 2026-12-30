import XCTest

final class WeighInTests: XCTestCase {
  @MainActor
  func testAWeightIsRecordedShownAndKept() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    // With no details saved there is nothing to record against.
    XCTAssertFalse(app.buttons["recordWeight"].exists)
    try reachYourGoal(app)
    try saveFirstGoal(app)

    XCTAssertGreaterThanOrEqual(app.buttons["recordWeight"].frame.height, 44)
    try recordWeight(["80"], from: "82", in: app, proof: "s3-record-weight")
    // A quarter of the way, so there is a celebration to leave.
    leaveCelebration(by: "Back to today", in: app)
    openGoal(app)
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
    try reachYourGoal(app)
    assertShown([weightRow("82 kg")], in: app)
    // Picked and not saved, which the weigh-in must leave.
    try spin(["74"], from: "Goal weight, Choose", to: "Goal weight, 74 kg", in: app)
    app.buttons["Lower daily energy by 50 calories"].tap()
    assertShown(["Daily energy, 2,200 calories"], in: app)

    try recordWeight(["82", ".5 kg"], from: "82", in: app)
    assertShown(
      [
        weightRow("82.5 kg"), "Goal weight, 74 kg", "8.5 kg to lose",
        "Daily energy, 2,200 calories",
      ],
      in: app)
    // The form opened afterwards has the new weight.
    app.buttons["About you"].tap()
    assertShown(["Weight now, 82.5 kg"], in: app)
  }

  /// The weight row as it is read out, recorded today.
  private func weightRow(_ weight: String) -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "dd/MM/yyyy"
    return "Weight now, \(weight), Last recorded \(format.string(from: Date()))"
  }
}
