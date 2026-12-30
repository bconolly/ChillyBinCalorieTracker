import Foundation

/// What a person weighed, and when they said so.
public struct WeighIn: Hashable, Sendable {
  public let weight: Weight
  public let at: Date
  public let day: LocalDay

  public init(weight: Weight, at: Date, day: LocalDay) {
    self.weight = weight.toTenth
    self.at = at
    self.day = day
  }
}

/// A weigh-in as a store keeps it, in plain values that are checked on the way back.
public struct WeighInRecord: Hashable, Sendable {
  public var kilograms: Double
  public var year, month, day: Int
  public var at: Date

  public init(kilograms: Double, year: Int, month: Int, day: Int, at: Date) {
    self.kilograms = kilograms
    self.year = year
    self.month = month
    self.day = day
    self.at = at
  }

  public init(_ weighIn: WeighIn) {
    self.init(
      kilograms: weighIn.weight.kilograms, year: weighIn.day.year, month: weighIn.day.month,
      day: weighIn.day.day, at: weighIn.at)
  }

  public func checked() throws(StoreError) -> WeighIn {
    guard let weight = Weight(kilograms: kilograms),
      let day = LocalDay(year: year, month: month, day: day)
    else { throw .unreadableData }
    return WeighIn(weight: weight, at: at, day: day)
  }
}

extension SavedProfile {
  /// The details once `weighIn` is the newest.
  public func weighed(_ weighIn: WeighIn) -> SavedProfile {
    var saved = self
    saved.profile.weight = weighIn.weight
    saved.weighedOn = weighIn.day
    return saved
  }
}

/// What a weigh-in newly passed. Only the highest is told.
public enum Milestone: Hashable, Sendable {
  /// From 1 to 3.
  case quarter(Int)
  case goalReached
}

/// Sprig before and after, from which what is new can be worked out.
public struct GrowthChange: Hashable, Sendable {
  public let before, after: Growth

  public init(before: Growth, after: Growth) {
    self.before = before
    self.after = after
  }
}

/// What recording a weight came to.
public struct WeighInResult: Hashable, Sendable {
  /// Nil when no quarter was newly passed.
  public let milestone: Milestone?
  /// Nil when growth cannot be told.
  public let growth: GrowthChange?

  /// `changes` are what was saved over `held`.
  init(of weighIn: WeighIn, saved changes: [TrackerChange], over held: TrackerData) {
    let move = (try? held.goal.get())?.after(.weighIn(weighIn.weight))
    milestone =
      switch move?.goal {
      case .active(_, let quarters): .quarter(quarters)
      case .reached: .goalReached
      default: nil
      }
    growth = (try? held.growth.get()).map { before in
      GrowthChange(before: before, after: DayLedger(growth: before).after(changes, on: held).growth)
    }
  }
}
