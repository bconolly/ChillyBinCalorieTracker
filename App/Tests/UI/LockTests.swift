import XCTest

/// Face ID cannot be passed on a simulator, so the answers are scripted. Both launches use one
/// empty store of their own.
final class LockTests: XCTestCase {
  @MainActor
  func testTheSwitchIsKeptAndTheNextLaunchIsLocked() throws {
    continueAfterFailure = false
    let store = UUID().uuidString
    let app = XCUIApplication()
    app.launchArguments = ["-temporaryStore", store, "-scriptedUnlock", "pass"]
    app.launch()
    openGoal(app)
    assertOnAboutYou(app)
    openSettings(app)
    let row = app.switches["Require Face ID"]
    XCTAssertTrue(row.waitForExistence(timeout: 30))
    XCTAssertEqual(row.value as? String, "0")
    flip("Require Face ID", in: app)
    let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: row)
    XCTAssertEqual(XCTWaiter.wait(for: [on], timeout: 30), .completed)
    // The check is made over the sheet, which stays.
    XCTAssertTrue(app.buttons["Done"].exists)
    try saveProof("s2-face-id-switch")
    closeSettings(app)
    assertTypingSurvivesAShortTimeAway(app)

    app.terminate()
    app.launchArguments = ["-temporaryStore", store, "-scriptedUnlock", "failOnce"]
    app.launch()
    let unlock = app.buttons["Unlock"]
    XCTAssertTrue(unlock.waitForExistence(timeout: 60))
    XCTAssertFalse(app.tabBars.firstMatch.exists)
    XCTAssertFalse(app.buttons["Log a meal"].exists)
    // Nothing saved is read behind the lock, so Sprig stands as it always does there.
    XCTAssertEqual(element("sprig", in: app).label, "Sprig with leaves")
    try saveProof("s2-locked")
    unlock.tap()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 30))
    XCTAssertTrue(unlock.waitForNonExistence(timeout: 10))
  }

  /// Under a minute away, so nothing locks, and the cover must give the keys back.
  @MainActor
  private func assertTypingSurvivesAShortTimeAway(_ app: XCUIApplication) {
    openToday(app)
    openForm(app)
    type("Toast", into: "Name", of: app)
    XCUIDevice.shared.press(.home)
    XCTAssertTrue(app.wait(for: .runningBackground, timeout: 30))
    app.activate()
    let name = app.textFields["Name"]
    XCTAssertTrue(name.waitForExistence(timeout: 30))
    XCTAssertEqual(name.value as? String, "Toast")
    // With no second try, as whether the first key after the cover arrives is what is tested.
    name.tap()
    name.typeText("s")
    XCTAssertEqual(name.value as? String, "Toasts")
  }
}
