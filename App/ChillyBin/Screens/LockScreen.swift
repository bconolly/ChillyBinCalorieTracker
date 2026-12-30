import SwiftUI
import Tracking

/// What covers the app: Sprig and the app's name, and the way back in when it is locked. It shows
/// nothing that is saved.
struct LockScreen: View {
  let keeper: AppLockKeeper

  var body: some View {
    Group {
      switch keeper.lock.state {
      case .unreadable:
        OpenFailure(what: "Your settings couldn't be opened.") { await keeper.read() }
      case .locked:
        face.footer("Unlock", isEnabled: !keeper.isChecking) { Task { await keeper.unlock() } }
      // Plain while the switch is read, so that nothing flashes by when it is off.
      case .unread:
        Color.clear
      case .off, .unlocked:
        face
      }
    }
    .themed()
  }

  private var face: some View {
    VStack(spacing: 16) {
      // Not as far as Sprig has grown, as nothing saved is read behind the lock.
      SprigView(growth: .standing)
        .frame(maxHeight: 280)
      ScreenTitle(title: "ChillyBin")
      if keeper.lock.state == .locked && keeper.hasNoPasscode {
        Text("Set a passcode on this iPhone in Settings, then tap Unlock.")
          .multilineTextAlignment(.center)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
