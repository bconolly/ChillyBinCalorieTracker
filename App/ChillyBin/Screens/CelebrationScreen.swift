import SwiftUI
import Tracking

/// What a milestone is met with. What it says is worked out by `Celebration`.
struct CelebrationScreen: View {
  let celebration: Celebration
  let backToToday: @MainActor () -> Void
  /// Offered first when the goal is reached.
  let setNewGoal: @MainActor () -> Void

  private var asks: Bool { celebration.asksForNewGoal }

  var body: some View {
    Page {
      VStack(spacing: 4) {
        ScreenTitle(title: celebration.headline)
        Text(celebration.message).keepsItsHeight()
      }
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(.top, 24)
      // Sized by the width alone, so that a younger Sprig is never drawn larger than a grown one.
      SprigView(growth: celebration.sprig, trimsSky: true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Confetti() }
      grown
    }
    .footer(
      asks ? "Set a new goal" : "Back to today", action: asks ? setNewGoal : backToToday
    ) {
      if asks {
        Button(action: backToToday) {
          Text("Back to today")
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .foregroundStyle(Theme.Pair.link.text.color)
      }
    }
    .themed()
  }

  @ViewBuilder private var grown: some View {
    if let words = celebration.grownWords {
      VStack(spacing: 4) {
        Text(words)
          .font(.title2.bold())
          .accessibilityAddTraits(.isHeader)
        if let new = celebration.newWords {
          Text(new)
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.mute.text.color)
        }
      }
      .multilineTextAlignment(.center)
      .keepsItsHeight()
      .frame(maxWidth: .infinity)
    }
  }
}

/// The mockup's confetti, lying still. It is decoration, so it is not read out.
private struct Confetti: View {
  /// A dot, or with a `turn` in degrees a strip, placed by its middle.
  private struct Piece {
    let x, y: Double
    let colour: RGB
    var turn: Double?
  }

  private static let red = RGB(0xEF5B5B)
  private static let yellow = RGB(0xF7B733)
  private static let blue = RGB(0x2F93D8)
  private static let green = RGB(0x8FD267)
  private static let purple = RGB(0x8E7BE0)
  private static let pink = RGB(0xF58FB0)

  /// The part of the mockup's picture that the pieces are placed in.
  private static let box = CGRect(x: -132, y: -228, width: 264, height: 242)

  private static let pieces = [
    Piece(x: -120, y: -190, colour: red),
    Piece(x: -92, y: -206, colour: yellow, turn: -19),
    Piece(x: -63, y: -188, colour: blue, turn: -41),
    Piece(x: -34, y: -220, colour: green),
    Piece(x: 4, y: -197, colour: purple, turn: -10),
    Piece(x: 42, y: -210, colour: pink, turn: 23),
    Piece(x: 71, y: -196, colour: red),
    Piece(x: 105, y: -204, colour: yellow, turn: -54),
    Piece(x: 124, y: -174, colour: blue, turn: -51),
    Piece(x: -117, y: -140, colour: green),
    Piece(x: 118, y: -126, colour: purple, turn: 45),
    Piece(x: -104, y: -76, colour: pink, turn: 8),
    Piece(x: 117, y: -86, colour: red),
    Piece(x: 97, y: -150, colour: yellow, turn: -48),
    Piece(x: -89, y: -168, colour: blue, turn: -14),
  ]

  var body: some View {
    Canvas { context, size in
      let box = Self.box
      let unit = min(size.width / box.width, size.height / box.height)
      context.translateBy(
        x: size.width / 2 - box.midX * unit, y: size.height / 2 - box.midY * unit)
      context.scaleBy(x: unit, y: unit)
      for piece in Self.pieces {
        var placed = context
        placed.translateBy(x: piece.x, y: piece.y)
        placed.rotate(by: .degrees(piece.turn ?? 0))
        let shape =
          piece.turn == nil
          ? Path(ellipseIn: CGRect(x: -6, y: -6, width: 12, height: 12))
          : Path(roundedRect: CGRect(x: -4, y: -8, width: 8, height: 16), cornerRadius: 3)
        placed.fill(shape, with: .color(piece.colour.color))
      }
    }
    .accessibilityHidden(true)
  }
}
