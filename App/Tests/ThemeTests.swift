import Testing

@testable import ChillyBin

@MainActor @Suite struct ThemeTests {
  @Test(arguments: Theme.Pair.allCases)
  func textReadsOnItsBackground(pair: Theme.Pair) {
    #expect(pair.text.contrast(with: pair.background) >= 4.5)
  }

  @Test func contrastIsWorkedOutAsWCAGDefinesIt() {
    #expect(abs(RGB(0x000000).contrast(with: RGB(0xFFFFFF)) - 21) < 0.001)
    #expect(abs(RGB(0xFFFFFF).contrast(with: RGB(0x000000)) - 21) < 0.001)
    #expect(abs(RGB(0x767676).contrast(with: RGB(0xFFFFFF)) - 4.54) < 0.01)
    #expect(abs(RGB(0x2F7D6D).contrast(with: RGB(0x2F7D6D)) - 1) < 0.001)
  }
}
