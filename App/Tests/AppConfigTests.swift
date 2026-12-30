import Foundation
import Testing

@Suite struct AppConfigTests {
  @Test func builtForIPhoneInPortraitOnly() {
    let info = Bundle.main.infoDictionary
    #expect(info?["UIDeviceFamily"] as? [Int] == [1])
    #expect(
      info?["UISupportedInterfaceOrientations"] as? [String] == ["UIInterfaceOrientationPortrait"])
  }

  @Test func saysWhyItUsesFaceID() {
    let why = Bundle.main.infoDictionary?["NSFaceIDUsageDescription"] as? String
    #expect(why?.isEmpty == false)
  }
}
