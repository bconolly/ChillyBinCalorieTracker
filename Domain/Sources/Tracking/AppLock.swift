import Foundation

/// Whether what is saved may be shown, under the "Require Face ID" switch.
public struct AppLock: Equatable, Sendable {
  public enum State: Equatable, Sendable {
    /// The switch has not been read yet.
    case unread
    /// The store would not open or be read, so the switch is not known. It can be read again.
    case unreadable
    case off, locked, unlocked
  }

  public enum Event: Equatable, Sendable {
    case read(Result<Bool, StoreError>)
    /// The phone has been asked to check its owner.
    case asked
    case checked(succeeded: Bool)
    /// The switch was moved and saved, after a successful check.
    case switched(isOn: Bool)
    /// The app left the front. The system's own prompt does that too, but never to the background.
    case left(at: Date, toBackground: Bool)
    case returned(at: Date)
  }

  public private(set) var state = State.unread
  /// Whether the contents have been allowed on screen, so that they may be built. They are then
  /// kept, so that typing survives a lock.
  public private(set) var hasBeenOpen = false
  private var awaySince: Date?
  private var isInBackground = false
  private var hasAsked = false

  public init() {}

  public var isOn: Bool { state == .locked || state == .unlocked }

  /// Whether the contents are to be out of sight.
  public var isCovered: Bool {
    switch state {
    case .off: false
    case .unlocked: awaySince != nil
    case .unread, .unreadable, .locked: true
    }
  }

  /// Whether to ask for a check unprompted: once each time it locks.
  public var shouldAsk: Bool { state == .locked && !hasAsked }

  public mutating func handle(_ event: Event) {
    switch event {
    case .read(let saved):
      guard state == .unread || state == .unreadable else { return }
      switch saved {
      case .success(let isOn): state = isOn ? .locked : .off
      // A switch that is there but cannot be read counts as on, never as off.
      case .failure(.unreadableData): state = .locked
      case .failure: state = .unreadable
      }
    case .asked:
      hasAsked = true
    case .checked(let succeeded):
      guard succeeded else { return }
      // The time the prompt kept the app from the front was not time away.
      if !isInBackground { awaySince = nil }
      if state == .locked { state = .unlocked }
    case .switched(let isOn):
      if isOn, state == .off { state = .unlocked }
      if !isOn, state == .unlocked { state = .off }
    case .left(let time, let toBackground):
      awaySince = awaySince ?? time
      if toBackground {
        isInBackground = true
        hasAsked = false
      }
    case .returned(let time):
      if state == .unlocked, let since = awaySince {
        let away = time.timeIntervalSince(since)
        if away < 0 || away > Rules.longestAwayUnlocked {
          state = .locked
          hasAsked = false
        }
      }
      awaySince = nil
      isInBackground = false
    }
    if state == .off || state == .unlocked { hasBeenOpen = true }
  }
}
