/// A rectangle in the units of the drawings, from its top left. Plain numbers, so that nothing here
/// depends on what draws them.
public struct DrawnBox: Equatable, Sendable {
  public let x, y, width, height: Double
}

/// Where the drawings go. The ground line is at zero.
public enum SprigLayout {
  /// What every stage's drawing covers.
  public static let box = DrawnBox(x: -140, y: -192, width: 280, height: 220)

  /// One for each of the garden's places, in the order the garden gains them.
  public static let places = [
    square(-136, -34, 34), square(59, -28, 34), square(81, -38, 38), square(110, -27, 30),
    square(62, -182, 34), square(38, 0, 26), square(-88, -10, 34), square(-138, -20, 50),
    square(-60, -178, 30), square(72, -5, 32), square(-50, 1, 26), square(-136, -188, 44),
  ]

  /// Where the count of the items without a place is shown.
  public static let morePlace = square(109, -182, 28)

  private static func square(_ x: Double, _ y: Double, _ size: Double) -> DrawnBox {
    DrawnBox(x: x, y: y, width: size, height: size)
  }
}

/// What Sprig's picture shows for how far it has grown. The drawings themselves are the app's.
extension Growth {
  /// What Sprig is drawn as where growth is not read: behind the lock, and when it cannot be.
  public static let standing = Growth(points: Rules.points(toReach: .leafy))!

  public var shownGardenItems: Int {
    min(gardenItems, Rules.gardenPlaces)
  }

  public var moreGardenItems: Int {
    gardenItems - shownGardenItems
  }

  /// The size of the whole picture against its frame, never above 1, so that it is never cut off.
  public var drawingScale: Double {
    Rules.leastDrawingScale + (1 - Rules.leastDrawingScale) * sizeWithinStage
  }

  public var pictureWords: String {
    switch stage {
    case .seed: "Sprig, a seed in its shell"
    case .sprout: "Sprig, a sprout"
    case .leafy: "Sprig with leaves"
    case .flower: "Sprig with a flower"
    case .garden:
      switch gardenItems {
      case 0: "Sprig in the garden"
      case 1: "Sprig in the garden with 1 item"
      default: "Sprig in the garden with \(gardenItems) items"
      }
    }
  }

  /// From 0 up to, but not, 1. The garden has no end, so it cannot start again at each item,
  /// which would draw Sprig smaller just as it gains one. It only ever nears 1.
  private var sizeWithinStage: Double {
    guard stage == .garden else { return progress }
    let itemsAndPart = Double(gardenItems) + progress
    return itemsAndPart / (itemsAndPart + 1)
  }
}

extension Result<Growth, StoreError> {
  /// What to draw Sprig as, whether or not growth can be read.
  public var drawn: Growth {
    (try? get()) ?? .standing
  }
}
