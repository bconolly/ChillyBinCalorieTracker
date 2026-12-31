import UIKit

/// A picture drawn for a test, one pixel to the point, with no transparency.
func drawnPicture(
  _ size: CGSize, draw: (UIGraphicsImageRendererContext) -> Void
) -> UIImage {
  let format = UIGraphicsImageRendererFormat()
  format.scale = 1
  format.opaque = true
  return UIGraphicsImageRenderer(size: size, format: format).image(actions: draw)
}
