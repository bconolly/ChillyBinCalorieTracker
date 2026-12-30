import XCTest

final class LaunchTests: XCTestCase {
  /// With no arguments, so that the app opens its own store.
  @MainActor
  func testLaunches() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["Log a meal"].waitForExistence(timeout: 60))
  }
}
