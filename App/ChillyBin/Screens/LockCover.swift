import SwiftUI
import Tracking

/// The app's contents, built only once the lock has let them be seen and then kept, so that what
/// is typed survives a lock.
struct LockGate<Content: View>: View {
  let keeper: AppLockKeeper
  let cover: LockCover
  @ViewBuilder let content: Content
  @State private var isCoverAttached = false

  var body: some View {
    ZStack {
      Theme.surface.color.ignoresSafeArea()
      if keeper.lock.showsContents(coverAttached: isCoverAttached) {
        content
      }
    }
    .background(CoverAnchor(cover: cover) { isCoverAttached = true })
    // Read here and not at launch, as iOS may start the app while the phone is locked.
    .task { await keeper.read() }
  }
}

/// Puts the lock screen over the app in a window of its own. A view laid over the contents would
/// sit under their sheets and alerts. It follows the scene and the lock directly, as the picture
/// for the app switcher is taken before a screen may be drawn again.
@MainActor final class LockCover: NSObject {
  private let keeper: AppLockKeeper
  private var window: UIWindow?
  /// The window that had the keys before the cover took them.
  private weak var covered: UIWindow?

  init(keeper: AppLockKeeper) {
    self.keeper = keeper
    super.init()
    observe(UIScene.willDeactivateNotification, #selector(willDeactivate))
    observe(UIScene.didEnterBackgroundNotification, #selector(didEnterBackground))
    observe(UIScene.didActivateNotification, #selector(didActivate))
    keeper.onChange = { [weak self] in self?.apply() }
  }

  func attach(to scene: UIWindowScene) {
    guard window?.windowScene !== scene else { return }
    // iOS can drop a scene and make another in the same run. The old window covers neither.
    window?.isHidden = true
    window?.rootViewController = nil
    let new = UIWindow(windowScene: scene)
    // Above alerts. The keyboard is higher still, so it is put away instead.
    new.windowLevel = .alert + 1
    let screen = UIHostingController(rootView: LockScreen(keeper: keeper))
    screen.view.accessibilityViewIsModal = true
    new.rootViewController = screen
    window = new
    apply()
  }

  private func observe(_ name: Notification.Name, _ action: Selector) {
    NotificationCenter.default.addObserver(self, selector: action, name: name, object: nil)
  }

  @objc private func willDeactivate() {
    keeper.left(toBackground: false)
  }

  @objc private func didEnterBackground() {
    keeper.left(toBackground: true)
  }

  @objc private func didActivate() {
    keeper.returned()
    // A store that would not open may open now.
    Task { await keeper.read() }
  }

  private func apply() {
    guard let window, let scene = window.windowScene else { return }
    let others = scene.windows.filter { $0 !== window }
    let isCovered = keeper.lock.isCovered
    if isCovered && window.isHidden {
      covered = scene.keyWindow
      // Puts the keyboard away. What was typed stays.
      UIView.performWithoutAnimation {
        for other in others { other.endEditing(true) }
      }
      window.makeKeyAndVisible()
    } else if !isCovered && !window.isHidden {
      window.isHidden = true
      (covered ?? others.first)?.makeKey()
    }
    // So that VoiceOver finds nothing under the cover.
    for other in others {
      other.accessibilityElementsHidden = isCovered
    }
    if keeper.lock.shouldAsk && scene.activationState == .foregroundActive {
      Task { await keeper.ask() }
    }
  }
}

/// Finds the scene for the cover, which SwiftUI does not hand out.
private struct CoverAnchor: UIViewRepresentable {
  let cover: LockCover
  let onAttach: @MainActor () -> Void

  func makeUIView(context: Context) -> AnchorView {
    AnchorView(cover: cover, onAttach: onAttach)
  }

  func updateUIView(_ view: AnchorView, context: Context) {}
}

private final class AnchorView: UIView {
  private let cover: LockCover
  private let onAttach: @MainActor () -> Void

  init(cover: LockCover, onAttach: @escaping @MainActor () -> Void) {
    self.cover = cover
    self.onAttach = onAttach
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) {
    fatalError("not made from a file")
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard let scene = window?.windowScene else { return }
    cover.attach(to: scene)
    // Later, as this can run while a screen is being drawn, when its state may not be changed.
    Task { onAttach() }
  }
}
