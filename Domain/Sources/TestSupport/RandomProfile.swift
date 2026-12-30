// Also compiled into the app's tests, for the store contract.
import Tracking

/// Anyone the rules accept, over the whole of every range. With `asPicked`, heights are whole
/// centimetres and weights go in 0.1 kg steps, as the pickers give them.
public func randomProfile(
  _ random: inout SeededGenerator, genders: [Gender] = Gender.allCases, asPicked: Bool = false
) -> Profile {
  let centimetres = Double.random(in: Rules.heights, using: &random)
  let kilograms = Double.random(in: Rules.weights, using: &random)
  return Profile(
    age: Age(years: .random(in: Rules.ages, using: &random))!,
    height: Height(centimetres: asPicked ? centimetres.rounded() : centimetres)!,
    gender: genders.randomElement(using: &random)!,
    weight: Weight(kilograms: asPicked ? (kilograms * 10).rounded() / 10 : kilograms)!,
    activity: ActivityLevel.allCases.randomElement(using: &random)!)
}

public func randomPickedProfile(_ random: inout SeededGenerator) -> Profile {
  randomProfile(&random, asPicked: true)
}

public func randomPickedWeight(_ random: inout SeededGenerator) -> Weight {
  randomPickedProfile(&random).weight
}

public func randomDay(_ random: inout SeededGenerator) -> LocalDay {
  // No day past the 28th, so that every month has it.
  LocalDay(
    year: .random(in: 1...9999, using: &random), month: .random(in: 1...12, using: &random),
    day: .random(in: 1...28, using: &random))!
}
