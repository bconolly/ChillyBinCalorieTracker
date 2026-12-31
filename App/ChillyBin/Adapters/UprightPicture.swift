import Foundation
import ImageIO
import Tracking

enum UprightPicture {
  /// The picture the right way up, its longest side no longer than the limit. A camera stores its
  /// pixels as the sensor sees them, and says beside them which way is up.
  static func decode(_ data: Data, longestSide: Int) throws -> CGImage {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: longestSide,
    ]
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw UnreadablePicture() }
    return image
  }
}
