import SwiftUI
import Tracking

/// How much of a chosen food was eaten.
struct FoodServeScreen: View {
  let model: TodayModel
  let onSaved: () -> Void
  @State private var draft: PortionDraft
  @State private var saving = Saving()
  @FocusState private var isWeighing: Bool
  @ScaledMetric private var figureSize: CGFloat = 56
  @Environment(\.dynamicTypeSize) private var typeSize

  init(model: TodayModel, food: Food, onSaved: @escaping () -> Void) {
    self.model = model
    self.onSaved = onSaved
    _draft = State(initialValue: PortionDraft(food))
  }

  var body: some View {
    let portion = try? draft.portion()
    ScrollViewReader { scroller in
      Page {
        NameHeading(name: draft.food.name)
        serves
        amount.id("amount")
        Spacer(minLength: 0)
        credit.frame(maxWidth: .infinity)
      }
      // The keyboard and what is pinned above it leave little room, so the field is brought up.
      .onReceive(
        NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)
      ) { _ in
        if isWeighing { scroller.scrollTo("amount") }
      }
    }
    .footer(
      "Save meal", isEnabled: portion != nil, action: save,
      above: { pinned(portion?.energy) }
    )
    .disabled(saving.isRunning)
    // Leaving now would have the save close whatever was opened next.
    .navigationBarBackButtonHidden(saving.isRunning)
    .interactiveDismissDisabled(saving.isRunning)
    .themed()
  }

  /// Always in sight above "Save meal".
  private func pinned(_ energy: Energy?) -> some View {
    VStack(spacing: 4) {
      if saving.failed {
        Text("That didn't save. Your choices are still here, so try Save meal again.")
          .font(.subheadline)
          .multilineTextAlignment(.center)
          .keepsItsHeight()
          // Capped, like the figure, so that it cannot push the field out of sight.
          .dynamicTypeSize(...DynamicTypeSize.accessibility1)
      }
      // Its room is kept with no portion, so that the field above does not move as one is typed.
      if let energy {
        figure(energy)
      } else {
        figure(.zero).hidden()
      }
    }
    .padding(.top, 8)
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
    VStack(alignment: .leading, spacing: 6) {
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
          .cardRow()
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
          .cardRow()
        }
      }
      if let problem {
        CardNotes {
          Text(problem).foregroundStyle(Theme.Pair.body.text.color)
        }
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
      case .refused(.tooMuchEnergy): "That is more energy than one meal can have."
      case .refused(.grams): "Use a whole number of grams from 1 to \(most)."
      case .refused(.serveCount), .refused(.notItsServe): "Choose a serve again."
      }
    }
  }

  private func figure(_ energy: Energy) -> some View {
    // Capped, as it is pinned and must leave room for the rest.
    let number = Text(energy.figureText(in: model.unit))
      .font(.system(size: min(figureSize, 80), weight: .bold))
    return Text("\(number) \(model.unit.symbol)")
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .keepsItsHeight()
      .accessibilityLabel(energy.spoken(in: model.unit))
      .accessibilityIdentifier("energy")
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

  private func save() {
    // What is on screen now, so that the energy stored is the energy shown.
    guard let portion = try? draft.portion() else { return }
    let id = draft.id
    saving.start {
      try await model.save(portion.meal(id: id, clock: model.clock))
      onSaved()
    }
  }
}
