import Foundation
import TestSupport
import Tracking

let labelPhoto = Data([1, 2, 3])
/// Confirmed by the phone's own reader: two columns that agree with the serving size.
let sureLabel = table([
  ["SERVING SIZE: 60 g"], [nil, "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
])
/// One column with one unit, which nothing on the label backs up.
let unsureLabel = lines(["Per serve", "Energy 900 kJ"])
/// A panel whose figures were not read.
let unreadPanel = lines(["NUTRITION INFORMATION", "Energy", "Protein", "Crunchy oats"])

/// The model's answer with this as the energy per serving of 30 g.
func servingAnswer(_ energy: String) -> LabelAnswer {
  LabelAnswer(
    showsEnergy: true, firstColumn: "Per serve", secondColumn: "Per 100 g", servingSize: "30 g",
    energyPerServing: energy, energyPer100: "none")
}

/// A keeper whose model cannot be asked.
@MainActor func keeperWithNoModel(_ reader: any LabelTextReader) -> LabelKeeper {
  LabelKeeper(reader: reader, asker: ScriptedLabelAsker())
}
