import TestSupport
import Testing
import Tracking

struct TrackerStoreTests {
  @Test func theFakeStoreKeepsTheContract() async throws {
    _ = try await checkTrackerStoreContract(InMemoryTrackerStore())
  }
}
