/// A sheet asked for with a flag. It is still up after the flag clears, until it has left the
/// screen, and nothing may be put over it until then.
public struct HeldSheet: Equatable, Sendable {
  /// What the sheet is bound to.
  public var isAsked = false
  public private(set) var isUp = false

  public init() {}

  public mutating func open() {
    isAsked = true
    isUp = true
  }

  /// Said once the sheet has gone, which can be after it was asked for again.
  public mutating func gone() {
    if !isAsked { isUp = false }
  }
}
