import SwiftUI
import UIKit

/// Since iOS 18, a drag in a sheet that starts on a button scrolls and then presses the button too
/// (FB18927179), which would open a food or remove one. This watches the finger, and once the
/// scroll view around it has begun to scroll, cancels whatever else was following that finger. It
/// never takes the drag for itself.
struct ScrollCancelsPress: UIGestureRecognizerRepresentable {
  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var hasCancelled = false

    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool { true }
  }

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> PassivePan {
    let pan = PassivePan()
    pan.cancelsTouchesInView = false
    pan.delaysTouchesBegan = false
    pan.delaysTouchesEnded = false
    pan.delegate = context.coordinator
    return pan
  }

  func handleUIGestureRecognizerAction(_ pan: PassivePan, context: Context) {
    if pan.state == .began { context.coordinator.hasCancelled = false }
    guard pan.state == .began || pan.state == .changed, !context.coordinator.hasCancelled,
      let touch = pan.touch
    else { return }
    var view = touch.view
    while let next = view, !(next is UIScrollView) { view = next.superview }
    guard let scroll = view as? UIScrollView,
      [.began, .changed].contains(scroll.panGestureRecognizer.state)
    else { return }
    context.coordinator.hasCancelled = true
    for other in touch.gestureRecognizers ?? []
    where other !== pan && !(other is UIPanGestureRecognizer) && other.isEnabled {
      // Turning a recogniser off cancels what it was following.
      other.isEnabled = false
      other.isEnabled = true
    }
  }
}

/// A pan that remembers its touch, which a recogniser does not give out.
final class PassivePan: UIPanGestureRecognizer {
  private(set) var touch: UITouch?

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if touch == nil { touch = touches.first }
    super.touchesBegan(touches, with: event)
  }

  override func reset() {
    super.reset()
    touch = nil
  }
}
