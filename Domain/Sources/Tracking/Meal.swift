import Foundation

/// Something eaten. A meal that exists has passed the checks.
public struct Meal: Identifiable, Hashable, Sendable {
  public enum Refusal: Error, Equatable {
    case noName, nameTooLong, nameNotPlain, tooMuchEnergy, noTime
  }

  /// Room for every name in the food table, so that a meal from it keeps its name.
  public static let longestName = 160
  /// One character can be built from any number of code points, so they are limited as well.
  static let mostNameScalars = 4 * longestName

  public let id: UUID
  public let name: String
  public let energy: Energy
  public let day: LocalDay
  public let loggedAt: Date

  /// For a meal saved earlier, whose day is kept as it was.
  public init(id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date)
    throws(Refusal)
  {
    guard energy.fitsAMeal else { throw .tooMuchEnergy }
    guard Self.isATime(loggedAt) else { throw .noTime }
    self.id = id
    self.name = try Self.checked(name)
    self.energy = energy
    self.day = day
    self.loggedAt = loggedAt
  }

  /// These only stop damaged data. Neither follows the limits for what may be entered, so that
  /// those can be tightened without making a meal already saved unreadable.
  static let mostSavedNameScalars = 4_000
  static let mostSavedKilojoules = 1_000_000

  /// For a row read back from a store. Nil for one that is damaged.
  public static func saved(id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date)
    -> Meal?
  {
    guard !name.allSatisfy(\.isWhitespace), name.unicodeScalars.count <= mostSavedNameScalars,
      energy.kilojoules <= mostSavedKilojoules, isATime(loggedAt)
    else { return nil }
    return Meal(unchecked: id, name: name, energy: energy, day: day, loggedAt: loggedAt)
  }

  private init(unchecked id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date) {
    self.id = id
    self.name = name
    self.energy = energy
    self.day = day
    self.loggedAt = loggedAt
  }

  /// A store keeps a time that is not a number as no value at all.
  private static func isATime(_ instant: Date) -> Bool {
    instant.timeIntervalSince1970.isFinite
  }

  /// For a meal eaten now.
  public init(id: UUID = UUID(), name: String, energy: Energy, clock: some Clock) throws(Refusal) {
    // Read once, so that the time and the day cannot fall either side of midnight.
    let now = clock.now
    try self.init(
      id: id, name: name, energy: energy, day: LocalDay(now, in: clock.timeZone),
      loggedAt: now)
  }

  /// The name as a meal keeps it.
  static func checked(_ name: String) throws(Refusal) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let scalars = trimmed.unicodeScalars
    guard scalars.count <= mostNameScalars, trimmed.count <= longestName else {
      throw .nameTooLong
    }
    var isVisible = false
    for scalar in scalars {
      guard isPlain(scalar) else { throw .nameNotPlain }
      switch scalar.properties.generalCategory {
      case .format, .nonspacingMark, .spacingMark, .enclosingMark, .spaceSeparator:
        continue
      default:
        isVisible = true
      }
    }
    guard isVisible else { throw .noName }
    return trimmed
  }

  /// The joiner builds many emoji. Other invisible marks can reorder or hide text.
  private static func isPlain(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .format: scalar == "\u{200D}"
    case .control, .lineSeparator, .paragraphSeparator: false
    default: true
    }
  }

  /// As much of `text` as a meal can take as its name, or empty when none of it can be one. Line
  /// breaks and tabs become spaces, and other marks a name cannot hold are left out.
  public static func name(from text: String) -> String {
    var plain = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      if isPlain(scalar) {
        plain.append(scalar)
      } else if scalar.properties.isWhitespace {
        plain.append(" ")
      }
    }
    var name = ""
    var scalars = 0
    for character in String(plain).trimmingCharacters(in: .whitespacesAndNewlines)
      .prefix(longestName)
    {
      scalars += character.unicodeScalars.count
      guard scalars <= mostNameScalars else { break }
      name.append(character)
    }
    return (try? checked(name)) ?? ""
  }
}

extension Sequence<Meal> {
  /// The sum of one day's meals. Zero when there are none.
  public func total(on day: LocalDay) -> Energy {
    reduce(.zero) { $1.day == day ? $0 + $1.energy : $0 }
  }
}
