import Foundation

/// Something eaten: one food or several. A meal that exists has passed the checks.
public struct Meal: Identifiable, Hashable, Sendable {
  public enum Refusal: Error, Equatable {
    case noName, nameTooLong, nameNotPlain, tooMuchEnergy, noTime
  }

  /// Why foods do not make a meal. Each food has been checked already.
  public enum FoodsRefusal: Error, Equatable {
    case noFoods, tooManyFoods, tooMuchEnergy, noTime
  }

  /// Room for every name in the food table, so that a meal from it keeps its name.
  public static let longestName = 160
  /// One character can be built from any number of code points, so they are limited as well.
  static let mostScalarsPerCharacter = 4
  static let mostNameScalars = mostScalarsPerCharacter * longestName

  public let id: UUID
  public let type: MealType
  /// In the order they were added. Never empty.
  public let foods: [MealFood]
  public let day: LocalDay
  public let loggedAt: Date

  /// Always the sum of the foods.
  public var energy: Energy {
    foods.energy
  }

  /// The foods' names in one line, to be shown and read out. Food names have commas of their
  /// own, so three or more are parted by semicolons: "A; B and C".
  public var name: String {
    let names = foods.map(\.name)
    guard names.count > 1, let last = names.last else { return names.first ?? "" }
    return "\(names.dropLast().joined(separator: "; ")) and \(last)"
  }

  /// For a meal of foods whose day is already known.
  public init(id: UUID, type: MealType, foods: [MealFood], day: LocalDay, loggedAt: Date)
    throws(FoodsRefusal)
  {
    guard !foods.isEmpty else { throw .noFoods }
    try Self.checkLimits(count: foods.count, energy: foods.energy)
    self.init(unchecked: id, type: type, foods: foods, day: day, loggedAt: loggedAt)
    guard Self.isATime(loggedAt) else { throw .noTime }
  }

  /// The most one meal can hold.
  static func checkLimits(count: Int, energy: Energy) throws(FoodsRefusal) {
    guard count <= Rules.foodsInAMeal.upperBound else { throw .tooManyFoods }
    guard energy.fitsAMeal else { throw .tooMuchEnergy }
  }

  /// For a meal of foods eaten now.
  public init(id: UUID = UUID(), type: MealType, foods: [MealFood], clock: some Clock)
    throws(FoodsRefusal)
  {
    // Read once, so that the time and the day cannot fall either side of midnight.
    let now = clock.now
    try self.init(
      id: id, type: type, foods: foods, day: LocalDay(now, in: clock.timeZone), loggedAt: now)
  }

  /// For a meal of one food whose day is already known.
  public init(
    id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date, type: MealType
  ) throws(Refusal) {
    let food = try MealFood(named: name, energy: energy)
    guard Self.isATime(loggedAt) else { throw .noTime }
    self.init(unchecked: id, type: type, foods: [food], day: day, loggedAt: loggedAt)
  }

  /// For a meal of one food eaten now.
  public init(
    id: UUID = UUID(), name: String, energy: Energy, clock: some Clock, type: MealType
  ) throws(Refusal) {
    // Read once, so that the time and the day cannot fall either side of midnight.
    let now = clock.now
    try self.init(
      id: id, name: name, energy: energy, day: LocalDay(now, in: clock.timeZone),
      loggedAt: now, type: type)
  }

  /// These only stop damaged data. None follows the limits for what may be entered, so that
  /// those can be tightened without making a meal already saved unreadable.
  static let mostSavedNameScalars = 4_000
  static let mostSavedKilojoules = 1_000_000
  static let mostSavedFoods = 1_000

  /// For a meal kept as one name and energy. With no `type` it is that of the time of day the
  /// meal was logged, in `timeZone`. Nil for one that is damaged.
  static func savedWithoutType(
    id: UUID, name: String, energy: Energy, day: LocalDay, loggedAt: Date,
    type: MealType? = nil, timeZone: TimeZone
  ) -> Meal? {
    guard let food = MealFood.saved(name: name, amount: "", energy: energy) else { return nil }
    return saved(
      id: id, type: type ?? .usual(at: loggedAt, in: timeZone), foods: [food], day: day,
      loggedAt: loggedAt)
  }

  /// For a meal of foods read back from a store. Nil for one that is damaged.
  public static func saved(
    id: UUID, type: MealType, foods: [MealFood], day: LocalDay, loggedAt: Date
  ) -> Meal? {
    guard isSound(foods, at: loggedAt) else { return nil }
    return Meal(unchecked: id, type: type, foods: foods, day: day, loggedAt: loggedAt)
  }

  private init(
    unchecked id: UUID, type: MealType, foods: [MealFood], day: LocalDay, loggedAt: Date
  ) {
    self.id = id
    self.type = type
    self.foods = foods
    self.day = day
    self.loggedAt = loggedAt
  }

  /// A store keeps a time that is not a number as no value at all.
  static func isATime(_ instant: Date) -> Bool {
    instant.timeIntervalSince1970.isFinite
  }

  /// Whether foods and their time, read back from a store, are within the outer limits.
  static func isSound(_ foods: [MealFood], at instant: Date) -> Bool {
    !foods.isEmpty && foods.count <= mostSavedFoods
      && foods.energy.kilojoules <= mostSavedKilojoules && isATime(instant)
  }

  /// A name read back from a store, within the outer limits.
  static func isSoundName(_ name: String) -> Bool {
    !isBlank(name) && name.unicodeScalars.count <= mostSavedNameScalars
  }

  /// Nothing but space, or nothing at all.
  static func isBlank(_ text: String) -> Bool {
    text.allSatisfy(\.isWhitespace)
  }

  /// The name as a meal keeps it.
  static func checked(_ name: String, longest: Int = longestName) throws(Refusal) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let scalars = Array(trimmed.unicodeScalars)
    guard scalars.count <= mostScalarsPerCharacter * longest, trimmed.count <= longest else {
      throw .nameTooLong
    }
    var isVisible = false
    for scalar in scalars {
      guard isPlain(scalar) else { throw .nameNotPlain }
      switch scalar.properties.generalCategory {
      case .format, .nonspacingMark, .spacingMark, .enclosingMark, .spaceSeparator:
        continue
      default:
        isVisible = isVisible || !looksBlank(scalar)
      }
    }
    guard isVisible else { throw .noName }
    guard fitting(scalars).count == scalars.count else { throw .nameNotPlain }
    return trimmed
  }

  /// Joiners and flag tags are invisible but needed in places, which `fitting` settles. Other
  /// invisible marks can reorder or hide text.
  private static func isPlain(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .format: isJoiner(scalar) || tags.contains(scalar.value)
    case .control, .lineSeparator, .paragraphSeparator: false
    default: true
    }
  }

  /// Nothing is drawn for it, or only space.
  private static func looksBlank(_ scalar: Unicode.Scalar) -> Bool {
    scalar.properties.isDefaultIgnorableCodePoint || scalar == "\u{2800}"
  }

  private static func isJoiner(_ scalar: Unicode.Scalar) -> Bool {
    scalar == "\u{200C}" || scalar == "\u{200D}"
  }

  private static let tags: ClosedRange<UInt32> = 0xE0000...0xE007F
  /// England, Scotland and Wales. Other tags after a black flag are not drawn.
  private static let flags = ["gbeng", "gbsct", "gbwls"].map { region in
    [0x1F3F4] + region.unicodeScalars.map { 0xE0000 + $0.value } + [0xE007F]
  }
  /// Arabic, the Indic scripts, Myanmar and Khmer, which spell words with joiners.
  private static let joiningScripts: [ClosedRange<UInt32>] = [
    0x0600...0x08FF, 0x0900...0x0DFF, 0x1000...0x109F, 0x1780...0x17FF, 0xFB50...0xFDFF,
    0xFE70...0xFEFC,
  ]

  /// `scalars` without the invisible ones that change nothing seen, which would let two names
  /// look the same.
  private static func fitting(_ scalars: [Unicode.Scalar]) -> [Unicode.Scalar] {
    var kept: [Unicode.Scalar] = []
    var index = 0
    while index < scalars.count {
      let scalar = scalars[index]
      if let flag = flags.first(where: { flag in
        scalars[index...].prefix(flag.count).map(\.value) == flag
      }) {
        kept += scalars[index..<index + flag.count]
        index += flag.count
        continue
      }
      let next = index + 1 < scalars.count ? scalars[index + 1] : nil
      let fits =
        if isJoiner(scalar) {
          joins(scalar, after: kept.last, before: next)
        } else if scalar.properties.isVariationSelector {
          selects(scalar, after: kept.last, before: next)
        } else {
          !looksBlank(scalar)
        }
      if fits { kept.append(scalar) }
      index += 1
    }
    return kept
  }

  /// Whether a variation selector can change how the character before it is drawn. After others
  /// it changes nothing seen.
  private static func selects(
    _ selector: Unicode.Scalar, after: Unicode.Scalar?, before: Unicode.Scalar?
  ) -> Bool {
    guard let base = after else { return false }
    return switch selector.value {
    // A digit, "#" or "*" is a picture only as a keycap.
    case 0xFE0E, 0xFE0F: base.properties.isEmoji && (base.value > 0x7F || before == "\u{20E3}")
    case 0x180B...0x180F: (0x1820...0x18AA).contains(base.value)
    default: base.properties.isIdeographic
    }
  }

  private static func joins(
    _ joiner: Unicode.Scalar, after: Unicode.Scalar?, before: Unicode.Scalar?
  ) -> Bool {
    guard let after, let before else { return false }
    func spells(_ scalar: Unicode.Scalar) -> Bool {
      !looksBlank(scalar) && joiningScripts.contains { $0.contains(scalar.value) }
    }
    // Digits and "#" count as emoji too, so only higher ones do here.
    func isPicture(_ scalar: Unicode.Scalar) -> Bool {
      scalar.value > 0x2000 && scalar.properties.isEmoji
    }
    if spells(after), spells(before) { return true }
    return joiner == "\u{200D}" && (isPicture(after) || after == "\u{FE0F}") && isPicture(before)
  }

  /// As much of `text` as a meal can take as its name, or empty when none of it can be one. Line
  /// breaks and tabs become spaces, and other marks a name cannot hold are left out.
  public static func name(from text: String, longest: Int = longestName) -> String {
    cutName(from: text, longest: longest).name
  }

  /// `name`, and whether either limit on its length left part of the text out.
  static func cutName(
    from text: String, longest: Int = longestName
  ) -> (name: String, isCut: Bool) {
    var plain = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      if isPlain(scalar) {
        plain.append(scalar)
      } else if scalar.properties.isWhitespace {
        plain.append(" ")
      }
    }
    var name: [Unicode.Scalar] = []
    let trimmed = String(plain).trimmingCharacters(in: .whitespacesAndNewlines)
    var isCut = trimmed.count > longest
    for character in trimmed.prefix(longest) {
      guard name.count + character.unicodeScalars.count <= mostScalarsPerCharacter * longest else {
        isCut = true
        break
      }
      name += character.unicodeScalars
    }
    // After the cut, which can leave a joiner with nothing to join.
    var fitted = String.UnicodeScalarView()
    fitted.append(contentsOf: fitting(name))
    return ((try? checked(String(fitted), longest: longest)) ?? "", isCut)
  }
}

extension Sequence<Meal> {
  /// The sum of one day's meals. Zero when there are none.
  public func total(on day: LocalDay) -> Energy {
    reduce(.zero) { $1.day == day ? $0 + $1.energy : $0 }
  }
}
