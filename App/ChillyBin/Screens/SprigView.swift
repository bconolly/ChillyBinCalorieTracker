import SwiftUI
import Tracking

/// Sprig as far as it has grown: the drawing of its stage, with the garden's items laid over it.
/// The whole picture grows from the ground line and never passes the sides or the foot.
struct SprigView: View {
  let growth: Growth
  /// Takes less height for a stage with empty sky above it, at the same size for a width. Only
  /// for where the width sets the size, as a limit on height would then draw Sprig larger.
  var trimsSky = false

  var body: some View {
    let box = SprigArt.box
    let top = trimsSky ? SprigArt.top(of: growth.stage) : box.minY
    Color.clear
      .aspectRatio(box.width / (box.maxY - top), contentMode: .fit)
      .overlay {
        GeometryReader { room in
          let unit = room.size.width / box.width
          picture(unit: unit)
            .frame(width: room.size.width, height: box.height * unit)
            .scaleEffect(growth.drawingScale, anchor: SprigArt.ground)
            // Stands on the foot, with any sky that was trimmed reaching above.
            .frame(height: room.size.height, alignment: .bottom)
        }
      }
      .accessibilityElement()
      .accessibilityLabel(growth.pictureWords)
      .accessibilityAddTraits(.isImage)
      .accessibilityIdentifier("sprig")
  }

  /// `unit` is the length on screen of one unit of the drawings.
  private func picture(unit: CGFloat) -> some View {
    ZStack(alignment: .topLeading) {
      Image(SprigArt.drawing(of: growth.stage))
        .resizable()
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

  /// The highest point a stage's picture needs. The garden's items and count use all of the sky.
  static func top(of stage: Growth.Stage) -> CGFloat {
    switch stage {
    case .seed: -108
    case .sprout: -118
    case .leafy: -134
    case .flower: -160
    case .garden: box.minY
    }
  }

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
