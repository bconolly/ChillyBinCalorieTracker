/// Words to be read out, held while the lock covers the app, as they may say what was read.
public struct HeldWords: Sendable {
  private var words: String?

  public init() {}

  /// Gives what to read out now, of `new` or of what was held. Nil while covered, when it is kept.
  public mutating func say(_ new: String?, isCovered: Bool) -> String? {
    words = new ?? words
    guard !isCovered else { return nil }
    defer { words = nil }
    return words
  }
}
