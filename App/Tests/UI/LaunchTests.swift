import XCTest

final class LaunchTests: XCTestCase {
  @MainActor
  func testLaunches() throws {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.staticTexts["ChillyBin"].waitForExistence(timeout: 60))

    let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["PROOF_DIR"])
    try XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: folder).appendingPathComponent("launch.png"))
  }
}
