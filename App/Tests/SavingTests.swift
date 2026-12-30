import Testing

@testable import ChillyBin

@MainActor @Suite struct SavingTests {
  @Test func doesNothingWhileASaveIsRunning() async {
    let saving = Saving()
    var saves = 0
    let first = saving.start { saves += 1 }
    let second = saving.start { saves += 1 }
    #expect(second == nil)
    await first?.value
    #expect(saves == 1)
  }
}
