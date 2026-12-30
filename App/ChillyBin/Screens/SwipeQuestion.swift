import SwiftUI
import UIKit

/// Has a swipe down on a held sheet ask, which SwiftUI gives no way to hear. It stands in front of
/// the sheet's own delegate and passes on to it all that it does not answer itself.
struct SwipeQuestion: UIViewControllerRepresentable {
  /// Nil when the sheet may just close.
  let ask: (@MainActor () -> Void)?

  func makeUIViewController(context: Context) -> Listener {
    Listener()
  }

  func updateUIViewController(_ listener: Listener, context: Context) {
    listener.delegate.ask = ask
    listener.listen()
  }

  final class Listener: UIViewController {
    fileprivate let delegate = Delegate()

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      listen()
    }

    fileprivate func listen() {
      var top: UIViewController = self
      while let parent = top.parent { top = parent }
      // Asked for before it is presented, UIKit would make the wrong one.
      guard top.presentingViewController != nil, let sheet = top.presentationController,
        sheet.delegate !== delegate
      else { return }
      delegate.next = sheet.delegate
      sheet.delegate = delegate
    }
  }

  fileprivate final class Delegate: NSObject, UIAdaptivePresentationControllerDelegate {
    var ask: (@MainActor () -> Void)?
    /// Read by the two methods of `NSObject` below, which UIKit calls on the main thread.
    nonisolated(unsafe) weak var next: (any UIAdaptivePresentationControllerDelegate)?

    override nonisolated func responds(to selector: Selector!) -> Bool {
      super.responds(to: selector) || next?.responds(to: selector) == true
    }

    override nonisolated func forwardingTarget(for selector: Selector!) -> Any? {
      next
    }

    func presentationControllerShouldDismiss(_ controller: UIPresentationController) -> Bool {
      ask == nil && next?.presentationControllerShouldDismiss?(controller) ?? true
    }

    func presentationControllerDidAttemptToDismiss(_ controller: UIPresentationController) {
      ask?()
      next?.presentationControllerDidAttemptToDismiss?(controller)
    }
  }
}
