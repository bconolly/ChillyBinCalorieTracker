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

/// A wheel that, when it opens with no figure picked, rests on "Choose", part way along so that
/// usual figures are near. Opened on a held figure, it has no such row.
struct UnsetWheel: View {
  let label: String
  @Binding var selection: Int?
  let range: ClosedRange<Int>
  let restingAt: Int
  let words: (Int) -> String
  /// Kept from when the wheel opens, so that no row goes from under a wheel being turned.
  @State private var openedEmpty: Bool

  init(
    label: String, selection: Binding<Int?>, range: ClosedRange<Int>, restingAt: Int,
    words: @escaping (Int) -> String
  ) {
    self.label = label
    _selection = selection
    self.range = range
    self.restingAt = restingAt
    self.words = words
    _openedEmpty = State(initialValue: selection.wrappedValue == nil)
  }

  var body: some View {
    Picker(label, selection: $selection) {
      ForEach(range.lowerBound..<restingAt, id: \.self) { Text(words($0)).tag(Int?.some($0)) }
      // A figure can be taken away under an open wheel, when the details it came from change.
      if openedEmpty || selection == nil {
        Text("Choose").tag(Int?.none)
      }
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
