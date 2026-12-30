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

  /// The screen can only be left again once a failed save is no longer running.
  @Test func aSaveThatThrowsStopsRunningAndSaysItFailed() async {
    struct Refused: Error {}
    let saving = Saving()
    let save = saving.start { throw Refused() }
    #expect(saving.isRunning)
    await save?.value
    #expect(!saving.isRunning)
    #expect(saving.failed)
  }
}
