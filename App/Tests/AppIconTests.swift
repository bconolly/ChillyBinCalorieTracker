import Foundation
import Testing

@MainActor @Suite struct AppIconTests {
  /// A misspelt or missing icon does not fail the build, and the phone then shows a blank one.
  @Test func theBuiltAppNamesItsIcon() throws {
    let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
    let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
    #expect(primary["CFBundleIconName"] as? String == "AppIcon")
  }
}
