import Foundation

/// SplitMix64: small, and the same numbers from the same seed on every platform.
public struct SeededGenerator: RandomNumberGenerator {
  private var state: UInt64

  public init(seed: UInt64) {
    state = seed
  }

  public mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var mixed = state
    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
    mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
    return mixed ^ (mixed >> 31)
  }
}

/// The seed in `PROPERTY_SEED`, to run a reported failure again, or else a new one.
public func propertySeed() -> UInt64 {
  guard let text = ProcessInfo.processInfo.environment["PROPERTY_SEED"] else {
    return UInt64.random(in: .min ... .max)
  }
  guard let seed = UInt64(text) else { fatalError("PROPERTY_SEED is not a whole number: \(text)") }
  return seed
}

/// Runs `holds` on generated cases and stops at the first that fails.
public func checkProperty(
  _ name: String = #function, cases: Int = 500, seed: UInt64 = propertySeed(),
  _ holds: (inout SeededGenerator) throws -> Bool
) rethrows -> Bool {
  var random = started(name, seed: seed)
  for index in 0..<cases where try !holds(&random) {
    return failed(name, at: index, seed: seed)
  }
  return true
}

/// `checkProperty` for cases that have to wait, such as ones that use a store.
public func checkAsyncProperty(
  _ name: String = #function, cases: Int = 500, seed: UInt64 = propertySeed(),
  isolation: isolated (any Actor)? = #isolation,
  _ holds: (inout SeededGenerator) async throws -> Bool
) async rethrows -> Bool {
  var random = started(name, seed: seed)
  for index in 0..<cases {
    if try await !holds(&random) { return failed(name, at: index, seed: seed) }
  }
  return true
}

private func started(_ name: String, seed: UInt64) -> SeededGenerator {
  // Written first and unbuffered, so that a case that crashes the run still leaves its seed.
  report("property \(name): PROPERTY_SEED=\(seed)")
  return SeededGenerator(seed: seed)
}

private func failed(_ name: String, at index: Int, seed: UInt64) -> Bool {
  report("property \(name) FAILED at case \(index): PROPERTY_SEED=\(seed)")
  return false
}

func report(_ line: String) {
  FileHandle.standardError.write(Data((line + "\n").utf8))
}
