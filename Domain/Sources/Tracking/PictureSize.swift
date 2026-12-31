/// A size a camera can take a photo at, in pixels.
public struct PictureSize: Equatable, Sendable {
  public let width: Int
  public let height: Int

  public init(width: Int, height: Int) {
    self.width = width
    self.height = height
  }

  public var longestSide: Int { max(width, height) }
  public var area: Int { width * height }

  /// The largest that is read at its full size, as more would only be scaled down again. The
  /// smallest where all are larger than that.
  public static func best(of offered: [PictureSize]) -> PictureSize? {
    let kept = offered.filter { $0.longestSide <= Rules.longestPictureSide }
    return kept.max { $0.area < $1.area } ?? offered.min { $0.area < $1.area }
  }
}
