import Foundation

/// Something eaten. A meal that exists has passed the checks.
public struct Meal: Identifiable, Hashable, Sendable {
  public enum Refusal: Error, Equatable {
    case noName, nameTooLong, nameNotPlain, tooMuchEnergy, noTime
  }

  public static let longestName = 40
  /// One character can be built from any number of code points, so they are limited as well.
  private static let mostNameScalars = 160

  public let id: UUID
  public let name: String
  public let energy: Energy
  public let day: LocalDay
  public let loggedAt: Date

  /// For a meal saved earlier, whose day is kept as it was.
  public init(id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date)
    throws(Refusal)
  {
    guard energy <= .mostPerMeal else { throw .tooMuchEnergy }
    // A store keeps a time that is not a number as no value at all.
    guard loggedAt.timeIntervalSince1970.isFinite else { throw .noTime }
    self.id = id
    self.name = try Self.checked(name)
    self.energy = energy
    self.day = day
    self.loggedAt = loggedAt
  }

  /// For a meal eaten now.
  public init(id: UUID = UUID(), name: String, energy: Energy, clock: some Clock) throws(Refusal) {
    // Read once, so that the time and the day cannot fall either side of midnight.
    let now = clock.now
    try self.init(
      id: id, name: name, energy: energy, day: LocalDay(now, in: clock.timeZone),
      loggedAt: now)
  }

  private static func checked(_ name: String) throws(Refusal) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let scalars = trimmed.unicodeScalars
    guard scalars.count <= mostNameScalars, trimmed.count <= longestName else {
      throw .nameTooLong
    }
    try checkCharacters(trimmed)
    return trimmed
  }

  /// Refuses a name that shows nothing or could hide or reorder text, whatever its length.
  static func checkCharacters(_ name: String) throws(Refusal) {
    var isVisible = false
    for scalar in name.unicodeScalars {
      switch scalar.properties.generalCategory {
      // The joiner builds many emoji. Other invisible marks can reorder or hide text.
      case .format where scalar != "\u{200D}", .control, .lineSeparator, .paragraphSeparator:
        throw .nameNotPlain
      case .format, .nonspacingMark, .spacingMark, .enclosingMark, .spaceSeparator:
        continue
      default:
        isVisible = true
      }
    }
    guard isVisible else { throw .noName }
  }
}

extension Sequence<Meal> {
  /// The sum of one day's meals. Zero when there are none.
  public func total(on day: LocalDay) -> Energy {
    reduce(.zero) { $1.day == day ? $0 + $1.energy : $0 }
  }
}
