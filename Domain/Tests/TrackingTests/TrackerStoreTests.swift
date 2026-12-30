import TestSupport
import Testing
import Tracking

struct TrackerStoreTests {
  @Test func theFakeStoreKeepsTheContract() async throws {
    _ = try await checkTrackerStoreContract(InMemoryTrackerStore())
  }

  @Test func theSameSeedTriesTheSameMeals() async throws {
    let first = try await checkTrackerStoreContract(InMemoryTrackerStore(), seed: 1)
    let again = try await checkTrackerStoreContract(InMemoryTrackerStore(), seed: 1)
    #expect(first == again)
  }
}
