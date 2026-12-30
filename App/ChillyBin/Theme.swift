struct RGB: Equatable {
  init(_ hex: UInt32) {}
  func contrast(with other: RGB) -> Double { 0 }
}

enum Theme {
  enum Pair: CaseIterable {
    case body
    var text: RGB { RGB(0) }
    var background: RGB { RGB(0) }
  }
}
