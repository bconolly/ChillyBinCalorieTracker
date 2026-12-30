/// A sheet asked for by naming what it shows. It is still up after that is cleared, until it has
/// left the screen, and nothing may be put over it until then.
public struct HeldSheet<Item> {
  /// What the sheet is bound to.
  public var item: Item?
  public private(set) var isUp = false

  public init() {}

  public mutating func open(_ item: Item) {
    self.item = item
    isUp = true
  }

  /// Said once a sheet has gone, which can be after the next one was asked for.
  public mutating func gone() {
    if item == nil { isUp = false }
  }
}

extension HeldSheet: Sendable where Item: Sendable {}

/// For a sheet that only has to be asked for, and is bound to a flag.
extension HeldSheet where Item == Void {
  public var isAsked: Bool {
    get { item != nil }
    set { item = newValue ? () : nil }
  }

  public mutating func open() {
    open(())
  }
}

extension Optional where Wrapped: Identifiable {
  /// For what a screen or sheet is open on: closes it only if it is still `opened`, so that one
  /// finishing late does not close another.
  public mutating func close(_ opened: Wrapped) {
    if self?.id == opened.id { self = nil }
  }
}
