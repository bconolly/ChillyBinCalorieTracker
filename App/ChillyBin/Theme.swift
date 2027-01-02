import SwiftUI

/// An sRGB colour as written in the mockups' style sheet.
struct RGB: Equatable {
  private let red, green, blue: Double

  init(_ hex: UInt32) {
    red = Double(hex >> 16 & 0xFF) / 255
    green = Double(hex >> 8 & 0xFF) / 255
    blue = Double(hex & 0xFF) / 255
  }

  var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }

  /// Relative luminance and contrast ratio as WCAG 2.1 defines them.
  private var luminance: Double {
    func linear(_ part: Double) -> Double {
      part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }

  func contrast(with other: RGB) -> Double {
    let (mine, theirs) = (luminance, other.luminance)
    return (max(mine, theirs) + 0.05) / (min(mine, theirs) + 0.05)
  }
}

/// The app is light only, as the mockups are.
enum Theme {
  static let surface = RGB(0xF1EFE9)
  static let card = RGB(0xFFFFFF)
  static let line = RGB(0xDFE3E2)
  static let accent = RGB(0x2F7D6D)
  private static let accentText = RGB(0x235F53)
  private static let ink = RGB(0x14202B)
  private static let inkMute = RGB(0x5B6671)

  static let corner: CGFloat = 12

  /// Every colour of text with what it is drawn on. Views take their text colours from here only,
  /// so that the contrast test covers them all.
  enum Pair: CaseIterable {
    case body, bodyOnCard, mute, muteOnCard, link, linkOnCard, button, buttonWaiting, problem,
      field, muteOnField, tinted

    var text: RGB {
      switch self {
      case .body, .bodyOnCard, .field: Theme.ink
      case .mute, .muteOnCard, .buttonWaiting, .muteOnField: Theme.inkMute
      case .link, .linkOnCard: Theme.accentText
      case .button: Theme.card
      case .tinted: Theme.accentText
      case .problem: RGB(0x7A4D06)
      }
    }

    var background: RGB {
      switch self {
      case .body, .mute, .link: Theme.surface
      case .bodyOnCard, .muteOnCard, .linkOnCard, .problem: Theme.card
      case .button: Theme.accent
      case .tinted: RGB(0xE7EFEC)
      case .buttonWaiting, .field, .muteOnField: Theme.line
      }
    }
  }
}

extension DynamicTypeSize {
  /// A label beside its value, or above it when the text is very large.
  var rowLayout: AnyLayout {
    isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(spacing: 10))
  }
}

/// The one filled button at the foot of a screen.
struct PrimaryButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    let pair: Theme.Pair = isEnabled ? .button : .buttonWaiting
    configuration.label
      .font(.headline)
      .foregroundStyle(pair.text.color)
      .frame(maxWidth: .infinity, minHeight: 50)
      .background(pair.background.color, in: .rect(cornerRadius: Theme.corner))
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}

/// The second button at the foot of a screen, under the filled one.
struct SecondButton: View {
  let title: String
  var isEnabled = true
  /// Tinted, as a button where the other one is filled and this one is as much a way on.
  var isFilled = false
  let action: @MainActor () -> Void

  var body: some View {
    let pair: Theme.Pair = isEnabled ? (isFilled ? .tinted : .link) : .mute
    Button(action: action) {
      Text(title)
        .font(.headline)
        .foregroundStyle(pair.text.color)
        .frame(maxWidth: .infinity, minHeight: isFilled ? 50 : 44)
        .background {
          if isFilled {
            RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.Pair.tinted.background.color)
          }
        }
        .contentShape(.rect)
    }
    .disabled(!isEnabled)
  }
}

extension View {
  /// Keeps all of its height however little is left, so that text is not cut short and wheels are
  /// not squashed. The screen scrolls instead.
  func keepsItsHeight() -> some View {
    fixedSize(horizontal: false, vertical: true)
  }

  /// A white group, as in the mockups.
  func card() -> some View {
    keepsItsHeight()
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.card.color, in: .rect(cornerRadius: Theme.corner))
  }

  /// The button at the foot of a screen, which stays in reach above the keyboard. It is filled,
  /// or tinted where it is a lesser way on.
  func footer(
    _ title: String, isEnabled: Bool = true, isShown: Bool = true, isTinted: Bool = false,
    addAnother: (@MainActor () -> Void)? = nil, action: @escaping @MainActor () -> Void
  ) -> some View {
    footer(
      title, isEnabled: isEnabled, isShown: isShown, isTinted: isTinted, addAnother: addAnother,
      action: action
    ) {}
  }

  /// The same, with what stays in sight above the button. `addAnother` puts "Add another food"
  /// below it.
  func footer<Above: View>(
    _ title: String, isEnabled: Bool = true, isShown: Bool = true, isTinted: Bool = false,
    addAnother: (@MainActor () -> Void)? = nil, action: @escaping @MainActor () -> Void,
    @ViewBuilder above: () -> Above
  ) -> some View {
    let above = above()
    // No gap, where what has scrolled past would show.
    return safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 0) {
        // Clear of what scrolls behind it, as the mockups leave it.
        above.padding(.horizontal, 16).padding(.top, 8)
        // Hidden without swapping the view, which would take the keyboard from a field above it.
        if isShown {
          Group {
            if isTinted {
              SecondButton(title: title, isEnabled: isEnabled, isFilled: true, action: action)
            } else {
              Button(title, action: action)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isEnabled)
            }
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 8)
          if let addAnother {
            SecondButton(title: "Add another food", isEnabled: isEnabled, action: addAnother)
          }
        }
      }
      .frame(maxWidth: .infinity)
      .background(Theme.surface.color)
    }
  }

  /// What every screen and sheet starts from.
  func themed() -> some View {
    background(Theme.surface.color)
      .foregroundStyle(Theme.Pair.body.text.color)
      .tint(Theme.Pair.link.text.color)
      // Body text is 17pt and the smallest used is 15pt, so smaller phone settings stop here.
      .dynamicTypeSize(.large...)
      .preferredColorScheme(.light)
  }
}
