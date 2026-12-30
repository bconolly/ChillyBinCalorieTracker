import SwiftUI
import Tracking

/// Sprig as far as it has grown: the drawing of its stage, with the garden's items laid over it.
/// The whole picture grows from the ground line and never passes its frame.
struct SprigView: View {
  let growth: Growth

  var body: some View {
    Image(SprigArt.drawing(of: growth.stage))
      .resizable()
      .scaledToFit()
      .overlay {
        GeometryReader { room in
          garden(unit: room.size.width / SprigArt.box.width)
        }
      }
      .scaleEffect(growth.drawingScale, anchor: SprigArt.ground)
      .accessibilityElement()
      .accessibilityLabel(growth.pictureWords)
      .accessibilityAddTraits(.isImage)
      .accessibilityIdentifier("sprig")
  }

  /// `unit` is the length on screen of one unit of the drawings.
  private func garden(unit: CGFloat) -> some View {
    ZStack(alignment: .topLeading) {
      ForEach(0..<growth.shownGardenItems, id: \.self) { index in
        Image(SprigArt.item(at: index))
          .resizable()
          .placed(in: SprigArt.places[index], unit: unit)
      }
      if growth.moreGardenItems > 0 {
        count(unit: unit)
          .placed(in: SprigArt.morePlace, unit: unit)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func count(unit: CGFloat) -> some View {
    // Sized with the picture, not with the text size, as it is part of the drawing.
    Text(verbatim: "+\(growth.moreGardenItems)")
      .font(.system(size: 13 * unit, weight: .semibold))
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .frame(width: SprigArt.morePlace.width * unit, height: 20 * unit)
      .background(Theme.card.color, in: .capsule)
      .overlay(Capsule().stroke(Theme.line.color, lineWidth: unit))
  }
}

/// The names of the drawings and where they go, in the units of the drawings.
enum SprigArt {
  /// What every stage's drawing covers. The ground line is at zero.
  static let box = CGRect(x: -140, y: -192, width: 280, height: 220)

  static let ground = UnitPoint(x: 0.5, y: -box.minY / box.height)

  /// In the order the garden gains them.
  static let places = [
    place(-136, -34, 34), place(59, -28, 34), place(81, -38, 38), place(110, -27, 30),
    place(62, -182, 34), place(38, 0, 26), place(-88, -10, 34), place(-138, -20, 50),
    place(-60, -178, 30), place(72, -5, 32), place(-50, 1, 26), place(-136, -188, 44),
  ]

  /// Where the count of the items without a place is shown.
  static let morePlace = place(109, -182, 28)

  static func drawing(of stage: Growth.Stage) -> String {
    "Sprig/\(stage)"
  }

  /// `index` counts from 0, the drawings from 1.
  static func item(at index: Int) -> String {
    String(format: "Sprig/item-%02d", index + 1)
  }

  private static func place(_ x: Double, _ y: Double, _ size: Double) -> CGRect {
    CGRect(x: x, y: y, width: size, height: size)
  }
}

extension View {
  /// Puts this at a place in the drawings, from the top left of a picture of the whole box.
  fileprivate func placed(in place: CGRect, unit: CGFloat) -> some View {
    frame(width: place.width * unit, height: place.height * unit)
      .offset(
        x: (place.minX - SprigArt.box.minX) * unit, y: (place.minY - SprigArt.box.minY) * unit)
  }
}
