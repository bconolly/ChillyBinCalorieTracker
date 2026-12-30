import XCTest

extension XCTestCase {
  /// Saves what is on screen where CI picks up its proof.
  @MainActor
  func saveProof(_ name: String) throws {
    let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["PROOF_DIR"])
    try XCUIScreen.main.screenshot().pngRepresentation
      .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
  }
}
