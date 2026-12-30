import XCTest

extension XCTestCase {
  /// A side of a touch target is at least 44pt. A measured frame is floating point, and a button
  /// of 44 can read as 43.99999999999997, so it may be a hair under.
  @MainActor
  func assertTouchSize(_ side: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertGreaterThanOrEqual(side, 44 - 0.01, file: file, line: line)
  }
}
