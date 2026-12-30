import Testing
import Tracking

/// Which heading a figure is under, and how its unit is given.
struct LabelColumnsTests {
  @Test(arguments: ["1.050 kJ", "1.0500 kJ", "1.050,5 kJ"])
  func aFullStopIsNeverReadAsThousands(figure: String) {
    let reading = LabelReading(
      table([
        ["Serving size 50 g"], [nil, "Per serve", "Per 100 g"], ["Energy", figure, "2.100 kJ"],
      ]))
    #expect(reading.offered == nil)
  }
}
