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

  /// When something happened, by the phone's clock and by one that nobody can set.
  public struct Moment: Equatable, Sendable {
    public let wall: Date
    public let elapsed: Duration

    public init(wall: Date, elapsed: Duration) {
      self.wall = wall
      self.elapsed = elapsed
    }

    public init(_ clock: any Clock) {
      self.init(wall: clock.now, elapsed: clock.elapsed)
    }
  }

  public enum Event: Equatable, Sendable {
    case read(Result<Bool, StoreError>)
    /// The phone has been asked to check its owner.
    case asked
    case checked(succeeded: Bool)
    /// The switch was moved and saved, after a successful check.
    case switched(isOn: Bool)
    /// The app left the front. The system's own prompt does that too, but never to the background.
    case left(at: Moment, toBackground: Bool)
    case returned(at: Moment)
  }

  public private(set) var state = State.unread
  /// Whether the contents have been allowed on screen, so that they may be built. They are then
  /// kept, so that typing survives a lock.
  public private(set) var hasBeenOpen = false
  private var awaySince: Moment?
  private var isInBackground = false
  private var hasAsked = false

  public init() {}

  public var isOn: Bool { state == .locked || state == .unlocked }

  public var needsReading: Bool { state == .unread || state == .unreadable }

  /// Only from unlocked can it be turned off.
  public func canSwitch(to isOn: Bool) -> Bool { state == (isOn ? .off : .unlocked) }

  /// Whether the contents may be in a window. While they are to be out of sight, they also need
  /// the cover to be over that window.
  public func showsContents(coverAttached: Bool) -> Bool {
    hasBeenOpen && (coverAttached || !isCovered)
  }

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
      guard needsReading else { return }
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
      if canSwitch(to: isOn) { state = isOn ? .unlocked : .off }
    case .left(let time, let toBackground):
      awaySince = awaySince ?? time
      if toBackground {
        isInBackground = true
        hasAsked = false
      }
    case .returned(let time):
      if state == .unlocked, let since = awaySince {
        // The wall clock can be set back to hide time away, so the other one is asked too.
        let wall = time.wall.timeIntervalSince(since.wall)
        let limit = Rules.longestAwayUnlocked
        if wall < 0 || wall > limit || time.elapsed - since.elapsed > .seconds(limit) {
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
