extension Meal {
  /// How a meal of today is read out: its type, its foods and its energy. With several foods
  /// each has its own energy, and the last is said to be the total so it is not taken for one.
  public func spoken(in unit: EnergyUnit) -> String {
    let total = energy.spoken(in: unit)
    let parts =
      foods.count == 1
      ? [foods[0].name, total]
      : foods.flatMap { [$0.name, $0.energy.spoken(in: unit)] } + ["total \(total)"]
    return ([type.name] + parts).joined(separator: ", ")
  }

  /// How a meal to log again is read out. It has no type, as a new one is filled in.
  public func spokenAgain(in unit: EnergyUnit) -> String {
    (foods.map(\.name) + [energy.spoken(in: unit)]).joined(separator: ", ")
  }
}
