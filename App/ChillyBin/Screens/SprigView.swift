import SwiftUI

/// Sprig as a seed with its sprout, drawn with the shapes and measurements of the Today mockup.
struct SprigView: View {
  var body: some View {
    Canvas { context, size in
      let scale = min(size.width / SprigDrawing.box.width, size.height / SprigDrawing.box.height)
      context.translateBy(x: size.width / 2, y: size.height)
      context.scaleBy(x: scale, y: scale)
      context.translateBy(x: -SprigDrawing.box.midX, y: -SprigDrawing.box.maxY)
      SprigDrawing.draw(in: context)
    }
    .aspectRatio(SprigDrawing.box.size, contentMode: .fit)
    .accessibilityElement()
    .accessibilityLabel("Sprig, a seed with a sprout")
    .accessibilityAddTraits(.isImage)
    .accessibilityIdentifier("sprig")
  }
}

/// Kept out of the view, so that the canvas may draw it from anywhere.
private enum SprigDrawing {
  static let box = CGRect(x: -108, y: -140, width: 216, height: 156)

  private static let outline = RGB(0x17324A).color
  private static let skin = RGB(0x8FD267).color
  private static let pale = RGB(0xD4F0A8).color

  /// The end of the left arm, where the bag hangs.
  private static let hand = (x: -78.0, y: -40.0)

  static func draw(in context: GraphicsContext) {
    context.fill(oval(0, 0, 104, 13), with: .color(RGB(0xCFE3B4).color))
    var sprig = context
    sprig.scaleBy(x: 0.86, y: 0.86)
    stroke(curve((0, -100), (-4, -110), (1, -116)), in: sprig, width: 5)
    leaf(in: sprig, turned: -22, size: 1, colour: RGB(0x4FAE57))
    leaf(in: sprig, turned: 200, size: 10.0 / 11, colour: RGB(0x66BD5C))
    for x in [-20.0, 20] {
      shape(oval(x, -5, 15, 8), in: sprig, fill: RGB(0x9A6A45).color, width: 3.5)
    }
    let left = curve((-44, -46), (-66, -54), (hand.x, hand.y))
    let right = curve((44, -48), (66, -56), (68, -76))
    for arm in [left, right] {
      stroke(arm, in: sprig, width: 13)
      stroke(arm, in: sprig, width: 7, colour: skin)
    }
    var body = Path()
    body.move(to: CGPoint(x: 0, y: -102))
    body.addCurve(to: point(52, -44), control1: point(30, -102), control2: point(52, -72))
    body.addCurve(to: point(0, -8), control1: point(52, -18), control2: point(30, -8))
    body.addCurve(to: point(-52, -44), control1: point(-30, -8), control2: point(-52, -18))
    body.addCurve(to: point(0, -102), control1: point(-52, -72), control2: point(-30, -102))
    body.closeSubpath()
    shape(body, in: sprig, fill: skin, width: 3.5)
    sprig.fill(oval(0, -27, 30, 17), with: .color(pale))
    stroke(curve((-34, -74), (-24, -90), (-8, -93)), in: sprig, width: 6, colour: pale)
    face(in: sprig)
    chillyBin(in: context)
    // Over the bag's handle, so that the hand is seen to hold it.
    shape(oval(hand.x, hand.y, 6.5, 6.5), in: sprig, fill: skin, width: 3)
  }

  private static func face(in context: GraphicsContext) {
    for side in [-1.0, 1] {
      context.fill(oval(19 * side, -57, 8, 9.44), with: .color(outline))
      context.fill(oval(19 * side + 3, -61, 3.04, 3.04), with: .color(.white))
      context.fill(oval(19 * side - 2.5, -53, 1.44, 1.44), with: .color(.white))
      context.fill(oval(32 * side, -43, 8, 5), with: .color(RGB(0xFF8F8F).color))
    }
    var mouth = curve((-10, -44), (0, -40), (10, -44))
    mouth.addQuadCurve(to: point(0, -31), control: point(9, -31))
    mouth.addQuadCurve(to: point(-10, -44), control: point(-9, -31))
    mouth.closeSubpath()
    shape(mouth, in: context, fill: RGB(0x7C2434).color, width: 2.6)
  }

  private static func chillyBin(in context: GraphicsContext) {
    var bin = context
    bin.translateBy(x: -67, y: 2.6)
    let box = Path(roundedRect: CGRect(x: -16, y: -28, width: 32, height: 28), cornerRadius: 6)
    shape(box, in: bin, fill: RGB(0x58A9D6).color, width: 3)
    stroke(curve((-9, -28), (0, -46), (9, -28)), in: bin, width: 4)
  }

  private static func leaf(
    in context: GraphicsContext, turned degrees: Double, size: Double, colour: RGB
  ) {
    var leaf = context
    leaf.translateBy(x: 1, y: -118)
    leaf.rotate(by: .degrees(degrees))
    var blade = curve((0, 0), (19.8 * size, -24.2 * size), (44 * size, -3.52 * size))
    blade.addQuadCurve(to: .zero, control: point(24.2 * size, 18.48 * size))
    blade.closeSubpath()
    shape(blade, in: leaf, fill: colour.color, width: 3)
    let rib = curve((4, -1), (19.8 * size, -5.28 * size), (33 * size, -3.52 * size))
    stroke(rib, in: leaf, width: 1.8)
  }

  private static func point(_ x: Double, _ y: Double) -> CGPoint {
    CGPoint(x: x, y: y)
  }

  private static func oval(_ x: Double, _ y: Double, _ across: Double, _ down: Double) -> Path {
    Path(ellipseIn: CGRect(x: x - across, y: y - down, width: across * 2, height: down * 2))
  }

  private static func curve(
    _ start: (Double, Double), _ control: (Double, Double), _ end: (Double, Double)
  ) -> Path {
    var path = Path()
    path.move(to: point(start.0, start.1))
    path.addQuadCurve(to: point(end.0, end.1), control: point(control.0, control.1))
    return path
  }

  private static func stroke(
    _ path: Path, in context: GraphicsContext, width: Double, colour: Color = outline
  ) {
    let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    context.stroke(path, with: .color(colour), style: style)
  }

  private static func shape(
    _ path: Path, in context: GraphicsContext, fill: Color, width: Double
  ) {
    context.fill(path, with: .color(fill))
    stroke(path, in: context, width: width)
  }
}
