import XCTest

final class CelebrationTests: XCTestCase {
  @MainActor
  func testHalfwayAndTheGoalAreEachCelebratedOnce() throws {
    continueAfterFailure = false
    let app = launchOnAboutYou()
    try reachYourGoal(app)
    try saveFirstGoal(app)

    try recordWeight(["77"], from: "82", in: app)
    assertCelebrated(
      [
        "Halfway!", "You’re halfway to your goal weight.", "Sprig has grown",
        "New: arms, feet and a chilly bin.",
      ], in: app)
    try saveProof("s3-celebration")
    leaveCelebration(by: "Back to today", in: app)
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 30))
    assertShown(["Sprig with leaves"], in: app)

    openGoal(app)
    try recordWeight(["74"], from: "77", in: app)
    assertCelebrated(
      [
        "You reached your goal!", "Sprig has grown",
        "New: a flower, a red bag, a tree and a butterfly.",
      ], in: app)
    XCTAssertGreaterThanOrEqual(app.buttons["Back to today"].frame.height, 44)
    try saveProof("s3-goal-reached")
    leaveCelebration(by: "Set a new goal", in: app)
    XCTAssertTrue(app.staticTexts["Your goal"].waitForExistence(timeout: 30))
    XCTAssertTrue(app.buttons["Goal weight, Choose"].exists)
  }

  @MainActor
  private func assertCelebrated(_ words: [String], in app: XCUIApplication) {
    assertShown(words, in: app)
    // Read only once the sheet it followed has gone.
    XCTAssertFalse(app.buttons["Save"].exists)
  }
}
