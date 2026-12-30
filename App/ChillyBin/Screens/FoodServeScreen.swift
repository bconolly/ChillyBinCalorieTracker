import SwiftUI
import Tracking

/// How much of a chosen food was eaten.
struct FoodServeScreen: View {
  let taker: FoodTaker
  @State private var draft: PortionDraft
  @State private var saving = Saving()
  @State private var refusal: String?
  @FocusState private var isWeighing: Bool
  @Environment(\.dynamicTypeSize) private var typeSize

  private var model: TodayModel { taker.model }

  init(taker: FoodTaker, food: Food) {
    self.taker = taker
    _draft = State(initialValue: PortionDraft(food))
  }

  var body: some View {
    let portion = try? draft.portion()
    Page {
      NameHeading(name: draft.food.name)
      serves
      // Off the pinned card while the number pad is up, which leaves it little room.
      if taker.isFirst && isWeighing {
        CardRows { MealTypeRow(type: taker.builder.type) }
      }
      Spacer(minLength: 0)
      credit.frame(maxWidth: .infinity)
    }
    .footer(
      taker.saveTitle, isEnabled: portion != nil, addAnother: addAnother,
      action: { submit(taker.take) },
      above: { pinned(portion?.energy) }
    )
    .disabled(saving.isRunning)
    .heldWhile(saving.isRunning)
    .themed()
  }

  private var addAnother: (@MainActor () -> Void)? {
    guard taker.isFirst else { return nil }
    return { submit(taker.list) }
  }

  /// Always in sight above "Save meal", so that the number pad scrolls nothing.
  private func pinned(_ energy: Energy?) -> some View {
    VStack(spacing: 4) {
      amount
      let failed =
        saving.failed
        ? "That didn't save. Your choices are still here, so try Save meal again." : nil
      if let words = refusal ?? failed {
        Text(words)
          .font(.subheadline)
          .multilineTextAlignment(.center)
          .keepsItsHeight()
      }
      // With no portion the reason takes the figure's room, so that nothing above it moves.
      ZStack {
        if let energy {
          EnergyFigure(energy: energy, unit: model.unit)
            .accessibilityIdentifier("energy")
        } else {
          EnergyFigure(energy: .zero, unit: model.unit).hidden()
        }
        if let problem {
          Text(problem)
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .keepsItsHeight()
        }
      }
    }
    .padding(.top, 8)
    // Capped, so that the largest text leaves room for the field and what is above.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private var serves: some View {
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
    let isChosen = draft.choice == choice
    return Button {
      draft.choice = choice
    } label: {
      HStack(spacing: 10) {
        Text(title)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "checkmark")
          .foregroundStyle(Theme.Pair.linkOnCard.text.color)
          .opacity(isChosen ? 1 : 0)
          .accessibilityHidden(true)
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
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
            .accessibilityHint(problem ?? "")
            .keyboardType(.numberPad)
            .focused($isWeighing)
            // Asked here, as the field is not there yet when "Grams" is tapped.
            .onAppear { isWeighing = true }
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        .cardRow(verticalPadding: 4)
      } else {
        layout {
          Text("Serves")
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
          Text("\(draft.count)")
            .bold()
            .accessibilityLabel("Serves, \(draft.count)")
          StepControl(
            lowerLabel: "Fewer serves", raiseLabel: "More serves",
            canLower: draft.count > Rules.serveCounts.lowerBound,
            canRaise: draft.count < Rules.serveCounts.upperBound
          ) { draft.count += $0 }
        }
        .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        .cardRow(verticalPadding: 4)
      }
      if taker.isFirst && !isWeighing {
        MealTypeRow(type: taker.builder.type)
      }
    }
  }

  private var problem: String? {
    do {
      _ = try draft.portion()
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

  /// The wording and links the data's licence asks for.
  private var credit: some View {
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
  }

  private func link(_ title: String, _ url: URL) -> some View {
    Link(destination: url) {
      Text(title)
        .foregroundStyle(Theme.Pair.link.text.color)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
    }
  }

  private func submit(
    _ use: @MainActor ([MealFood], Saving) throws(Meal.FoodsRefusal) -> Void
  ) {
    // What is on screen now, so that the energy stored is the energy shown.
    guard let portion = try? draft.portion() else { return }
    saving.clear()
    let food: MealFood
    do throws(MealFood.Refusal) {
      food = try portion.mealFood()
    } catch {
      let words = error.words(in: model.unit)
      refusal = words
      announce(words)
      return
    }
    refusal = refusalWords { () throws(Meal.FoodsRefusal) in try use([food], saving) }
  }
}
