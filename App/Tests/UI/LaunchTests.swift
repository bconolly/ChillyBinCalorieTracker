import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testLaunches() throws {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 60))
    try saveProof("launch")
  }
}
