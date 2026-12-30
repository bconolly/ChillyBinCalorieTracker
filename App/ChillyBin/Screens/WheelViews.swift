import SwiftUI
import Tracking

/// A row that opens and closes the wheels for one value.
struct WheelRow: View {
  let label: String
  let value: String
  let toggle: @MainActor () -> Void

  var body: some View {
    Button(action: toggle) {
      DetailRow(label: label, value: value, canPick: true)
    }
    .accessibilityLabel(DetailRow.spoken(label, value))
  }
}

/// A wheel that rests on "Choose" until a figure is picked, part way along so that usual
/// figures are near.
struct UnsetWheel: View {
  let label: String
  @Binding var selection: Int?
  let range: ClosedRange<Int>
  let restingAt: Int
  let words: (Int) -> String

  var body: some View {
    Picker(label, selection: $selection) {
      ForEach(range.lowerBound..<restingAt, id: \.self) { Text(words($0)).tag(Int?.some($0)) }
      Text("Choose").tag(Int?.none)
      ForEach(restingAt...range.upperBound, id: \.self) { Text(words($0)).tag(Int?.some($0)) }
    }
    .pickerStyle(.wheel)
    .labelsHidden()
  }
}

/// Whole kilograms, with tenths beside them.
struct WeightWheels: View {
  @Binding var pick: WeightPick
  let restingAt: Int

  var body: some View {
    HStack(spacing: 0) {
      UnsetWheel(
        label: "Kilograms", selection: $pick.kilograms, range: AboutYou.weights,
        restingAt: restingAt, words: { "\($0)" }
      )
      .clipped()
      Picker("Tenths of a kilogram", selection: $pick.tenth) {
        ForEach(pick.tenths, id: \.self) { Text(".\($0) kg").tag($0) }
      }
      .pickerStyle(.wheel)
      .labelsHidden()
      .clipped()
      .disabled(pick.kilograms == nil)
    }
    .centredOnCard()
  }
}
