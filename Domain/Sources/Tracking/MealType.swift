import Foundation

/// Which meal of the day something was. The raw value is what is stored, so it never changes.
public enum MealType: String, CaseIterable, Sendable {
  case breakfast = "breakfast"
  case lunch = "lunch"
  case dinner = "dinner"
  case snack = "snack"

  /// As shown on screen.
  public var name: String {
    switch self {
    case .breakfast: "Breakfast"
    case .lunch: "Lunch"
    case .dinner: "Dinner"
    case .snack: "Snack"
    }
  }

  /// What a meal added to an earlier day starts as, as the time now says nothing of when it was
  /// eaten: the first main meal that day lacks, or a snack. `logged` is that day's types.
  public static func missed(logged: Set<MealType>) -> MealType {
    [breakfast, lunch, dinner].first { !logged.contains($0) } ?? snack
  }

  /// `usual(at:in:logged:)` for now.
  public static func usual(on clock: some Clock, logged: Set<MealType>) -> MealType {
    usual(at: clock.now, in: clock.timeZone, logged: logged)
  }

  /// What a meal is filled in as: the meal of that time of day where the phone is, or a snack
  /// when there is none or one is in `logged`, the types already logged that day.
  public static func usual(at instant: Date, in timeZone: TimeZone, logged: Set<MealType> = [])
    -> MealType
  {
    // The wall clock, so that the hours hold on the days that daylight saving starts and ends.
    let seconds = LocalDay.wallSeconds(instant, in: timeZone)
    let intoDay = seconds - (seconds / 86_400).rounded(.down) * 86_400
    let hour = Int(intoDay / 3600)
    let timed: MealType =
      if Rules.breakfastHours.contains(hour) {
        .breakfast
      } else if Rules.lunchHours.contains(hour) {
        .lunch
      } else if Rules.dinnerHours.contains(hour) {
        .dinner
      } else {
        .snack
      }
    return logged.contains(timed) ? .snack : timed
  }
}
