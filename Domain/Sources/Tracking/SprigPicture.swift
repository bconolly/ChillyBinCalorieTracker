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
