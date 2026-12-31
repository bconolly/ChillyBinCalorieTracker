import SwiftUI
import Tracking

/// The parts of a screen on which it is chosen how much of one food was eaten.

/// The food's name and serves, what else its screen has, and the credit at the foot.
struct ServePage<Middle: View>: View {
  @Binding var draft: PortionDraft
  /// Called when "Grams" is tapped while it is already chosen.
  var gramsAgain: @MainActor () -> Void = {}
  @ViewBuilder let middle: Middle

  var body: some View {
    Page {
      NameHeading(name: draft.food.name)
      ServeChoices(draft: $draft, gramsAgain: gramsAgain)
      middle
      Spacer(minLength: 0)
      FoodCredit()
    }
  }
}

/// The food's own serves, and by weight.
private struct ServeChoices: View {
  @Binding var draft: PortionDraft
  let gramsAgain: @MainActor () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      CardNotes { Text("Serve size") }
      CardRows {
        // By place, as two serves of a food can read the same.
        ForEach(Array(draft.food.serves.enumerated()), id: \.offset) { _, serve in
          choice(serve.text, .serve(serve))
        }
        choice("Grams", .grams)
      }
    }
  }

  private func choice(_ title: String, _ choice: PortionDraft.Choice) -> some View {
    ChoiceRow(title: title, isChosen: draft.choice == choice) {
      if choice == .grams && draft.choice == .grams { gramsAgain() }
      draft.choice = choice
    }
  }
}

/// How many serves or what weight, and the energy of it, which stay in sight above the button so
/// that the number pad scrolls nothing.
struct ServeFoot: View {
  @Binding var draft: PortionDraft
  let isWeighing: FocusState<Bool>.Binding
  let unit: EnergyUnit
  /// Why the food could not be kept.
  var failure: String?
  /// The type of the meal, where it is chosen here.
  var mealType: Binding<MealType>?
  /// True while the weight shown is one the food already had, which brings up no number pad
  /// until it is tapped.
  var holdsPad: Binding<Bool> = .constant(false)
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let energy = (try? draft.portion())?.energy
    VStack(spacing: 4) {
      amount
      if let failure { PinnedNote(words: failure) }
      // With no portion the reason takes the figure's room, so that nothing above it moves.
      ZStack {
        if let energy {
          EnergyFigure(energy: energy, unit: unit)
            .accessibilityIdentifier("energy")
        } else {
          EnergyFigure(energy: .zero, unit: unit).hidden()
        }
        if let problem = draft.problemWords { PinnedNote(words: problem) }
      }
    }
    .onChange(of: draft.choice) { holdsPad.wrappedValue = false }
    // Capped, so that the largest text leaves room for the field and what is above.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private var amount: some View {
    CardRows {
      let layout = typeSize.rowLayout
      if draft.choice == .grams {
        layout {
          Text("Weight in grams")
            .accessibilityHidden(true)
          TextField("", text: $draft.grams)
            .accessibilityLabel("Weight in grams")
            .accessibilityHint(draft.problemWords ?? "")
            .keyboardType(.numberPad)
            .focused(isWeighing)
            // Asked here, as the field is not there yet when "Grams" is tapped.
            .onAppear { if !holdsPad.wrappedValue { isWeighing.wrappedValue = true } }
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        .cardRow(verticalPadding: 4)
      } else {
        CountRow(
          label: "Serves", count: "\(draft.count)", lowerLabel: "Fewer serves",
          raiseLabel: "More serves", canLower: draft.count > Rules.serveCounts.lowerBound,
          canRaise: draft.count < Rules.serveCounts.upperBound
        ) { draft.count += $0 }
      }
      if let mealType, !isWeighing.wrappedValue {
        MealTypeRow(type: mealType)
      }
    }
  }
}

extension PortionDraft {
  /// What is wrong with what is chosen.
  fileprivate var problemWords: String? {
    do {
      _ = try portion()
      return nil
    } catch {
      let most = Rules.grams.upperBound
      return switch error {
      case .noGrams: "Enter the weight in grams."
      case .refused(.tooMuchEnergy): Meal.FoodsRefusal.tooMuchEnergy.words
      case .refused(.grams): "Use a whole number of grams from 1 to \(most)."
      case .refused(.serveCount), .refused(.notItsServe): "Choose a serve again."
      }
    }
  }
}

/// The wording and links the food data's licence asks for.
private struct FoodCredit: View {
  var body: some View {
    VStack(spacing: 0) {
      Text(FoodTable.credit)
        .foregroundStyle(Theme.Pair.mute.text.color)
        .multilineTextAlignment(.center)
        .keepsItsHeight()
      SideBySide(spacing: 16) {
        link("CC BY 4.0 licence", FoodTable.licence)
        link("AUSNUT 2023 data", FoodTable.source)
      }
    }
    .font(.subheadline)
    .frame(maxWidth: .infinity)
  }

  private func link(_ title: String, _ url: URL) -> some View {
    Link(destination: url) {
      LinkWords(title: title)
    }
  }
}
