import Foundation
import Testing

@MainActor @Suite struct AppIconTests {
  /// Without the icon setting the build still succeeds, and the app has no icon.
  @Test func theBuiltAppNamesItsIcon() throws {
    let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
    let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
    #expect(primary["CFBundleIconName"] as? String == "AppIcon")
  }
}
