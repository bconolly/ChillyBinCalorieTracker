/// The details a person gave, and the day they said what they weighed.
public struct SavedProfile: Hashable, Sendable {
  public var profile: Profile
  public var weighedOn: LocalDay

  public init(profile: Profile, weighedOn: LocalDay) {
    self.profile = profile
    self.weighedOn = weighedOn
  }
}

/// Saved details as a store keeps them, in plain values that are checked on the way back.
public struct ProfileRecord: Hashable, Sendable {
  public var age: Int
  public var centimetres: Double
  public var gender: String
  public var kilograms: Double
  public var activity: String
  public var year, month, day: Int

  public init(
    age: Int, centimetres: Double, gender: String, kilograms: Double, activity: String,
    year: Int, month: Int, day: Int
  ) {
    self.age = age
    self.centimetres = centimetres
    self.gender = gender
    self.kilograms = kilograms
    self.activity = activity
    self.year = year
    self.month = month
    self.day = day
  }

  public init(_ saved: SavedProfile) {
    self.init(
      age: saved.profile.age.years, centimetres: saved.profile.height.centimetres,
      gender: saved.profile.gender.rawValue, kilograms: saved.profile.weight.kilograms,
      activity: saved.profile.activity.rawValue, year: saved.weighedOn.year,
      month: saved.weighedOn.month, day: saved.weighedOn.day)
  }

  public func checked() throws(StoreError) -> SavedProfile {
    guard let age = Age(years: age), let height = Height(centimetres: centimetres),
      let gender = Gender(rawValue: gender), let weight = Weight(kilograms: kilograms),
      let activity = ActivityLevel(rawValue: activity),
      let weighedOn = LocalDay(year: year, month: month, day: day)
    else { throw .unreadableData }
    let profile = Profile(
      age: age, height: height, gender: gender, weight: weight, activity: activity)
    return SavedProfile(profile: profile, weighedOn: weighedOn)
  }
}
