import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// How the capture screen reads a photo of a label.
  @Entry var labelReader: any LabelTextReader = VisionLabelReader()
  /// What reads the panel where the reader is not sure.
  @Entry var labelAsker: any LabelAsker = OnDeviceLabelAsker()
}

/// The photo of a label being read, then what was read, to be checked before it is kept.
struct LabelResultScreen: View {
  let taker: FoodTaker
  let label: LabelKeeper
  let taken: TakenPhoto
  /// The label as it is shown, which is held only in memory and goes with this screen.
  @State private var photo: UIImage?
  /// What was read, until it can be read out.
  @State private var unsaid = HeldWords()
  @Environment(AppLockKeeper.self) private var lock

  var body: some View {
    // Not a `Group`, which would start the task again with each thing shown.
    ZStack {
      if let proposal = label.proposal {
        LabelCheck(taker: taker, label: label, proposal: proposal, photo: photo)
      } else if case .unavailable(let reason) = label.draft.state {
        unread(reason)
      } else {
        Self.reading(typeIt: taken.typeIt)
      }
    }
    .task { await read() }
    .onChange(of: lock.lock.isCovered) { unsaid.readOut(nil, behind: lock) }
  }

  /// While a label is read, and before its photo arrives.
  static func reading(typeIt: @escaping @MainActor () -> Void) -> some View {
    VStack(spacing: 8) {
      Notice(words: readingWords, note: PhotoResultScreen.momentWords)
        .clipShape(.rect(cornerRadius: Theme.corner))
      typeItButton(typeIt)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private func unread(_ reason: MealDraft.Reason) -> some View {
    VStack(spacing: 8) {
      Notice(words: reason.words)
        .clipShape(.rect(cornerRadius: Theme.corner))
      Button("Retake photo", action: taken.retake)
        .buttonStyle(PrimaryButtonStyle())
      Self.typeItButton(taken.typeIt)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private static func typeItButton(_ typeIt: @escaping @MainActor () -> Void) -> some View {
    SecondButton(title: "Type it in", action: typeIt)
      .accessibilityIdentifier("captureTypeIt")
  }

  static let readingWords = "Reading the label"
  /// The longest side the photo is decoded at to be shown, which needs less than reading it.
  private static let shownSide = 2048

  private func read() async {
    guard label.draft.state == .analysing else { return }
    await label.read(taken.picture)
    // Cancelled, so the bytes are needed to read it again.
    guard label.draft.state != .analysing else { return }
    if let proposal = label.proposal {
      unsaid.readOut(proposal.arrivalWords, behind: lock)
      photo = await UIImage.shown(taken.picture, longestSide: Self.shownSide, cropped: label.crop)
    } else if case .unavailable(let reason) = label.draft.state {
      unsaid.readOut(reason.words, behind: lock)
    }
    taken.used()
  }
}

extension LabelResultScreen {
  /// The one line above the buttons. What is wrong with the food now comes first, so that what
  /// was said of an earlier try never hides it.
  static func note(problem: String?, refusal: String?, failure: String?) -> String? {
    problem ?? refusal ?? failure
  }
}

/// What was read, with what can be changed about it.
private struct LabelCheck: View {
  let taker: FoodTaker
  let label: LabelKeeper
  let proposal: LabelProposal
  let photo: UIImage?
  @State private var submission = Submission()
  @State private var isFixing = false
  @FocusState private var isNaming: Bool

  private var unit: EnergyUnit { taker.model.unit }

  var body: some View {
    Page {
      if let photo { shown(photo) }
      total
      CardRows {
        nameRow
        if taker.isFirst { MealTypeRow(type: taker.builder.type) }
        servings
        readNumber
        if proposal.needsChecking { check }
        LinkRow(title: "Fix the label number") { isFixing = true }
      }
    }
    .checkedFooter(
      taker, submission, problem: proposal.problem.map { $0.words(for: proposal, in: unit) },
      shown: proposal, addAnother: addAnother, save: { submit(.saveMeal) }
    )
    .navigationDestination(isPresented: $isFixing) {
      FixNumberScreen(label: label, unit: unit) { isFixing = false }
    }
  }

  private func shown(_ photo: UIImage) -> some View {
    Image(uiImage: photo)
      .resizable()
      .scaledToFit()
      .frame(maxWidth: .infinity)
      .frame(height: 220)
      .padding(12)
      .background(Theme.card.color, in: .rect(cornerRadius: Theme.corner))
      .accessibilityLabel("Photo of the label")
  }

  /// In both units, whichever is chosen for the rest of the app.
  private var total: some View {
    VStack(alignment: .leading, spacing: 0) {
      EnergyFigure(energy: proposal.total, unit: .kilojoules, lead: "Total")
        .accessibilityIdentifier("label-total")
      Text(proposal.total.text(in: .calories))
        .font(.title2.bold())
        .accessibilityLabel(proposal.total.spoken(in: .calories))
        .accessibilityIdentifier("label-total-calories")
    }
  }

  private var nameRow: some View {
    FieldRow(
      label: "Name", focus: { isNaming = true },
      field: {
        TextField(
          "",
          // Read where it is kept, as `proposal` lags a keystroke behind until the next redraw.
          text: Binding(
            get: { label.proposal?.name ?? proposal.name }, set: { label.draft.rename($0) }),
          prompt: Text("Name this food").foregroundStyle(Theme.Pair.muteOnCard.text.color)
        )
        .focused($isNaming)
        .submitLabel(.done)
      })
  }

  private var servings: some View {
    CountRow(
      label: "Servings", note: proposal.servingSize.map { "\($0.text) each" },
      count: proposal.servingsText, lowerLabel: "Fewer servings", raiseLabel: "More servings",
      canLower: proposal.canLower, canRaise: proposal.canRaise
    ) { label.draft.step($0) }
  }

  private var readNumber: some View {
    let read = proposal.read
    return DetailRow(
      label: proposal.readTitle, value: read.text(in: .kilojoules),
      note: proposal.isCorrected ? nil : "Read from the label",
      spokenValue: "\(read.spoken(in: .kilojoules)), \(read.spoken(in: .calories))",
      valueNote: read.text(in: .calories)
    )
    .accessibilityIdentifier("label-read")
  }

  @ViewBuilder private var check: some View {
    Text("Check this number")
      .bold()
      .foregroundStyle(Theme.Pair.problem.text.color)
      .cardRow()
    LinkRow(title: "This number is right") {
      label.draft.confirm()
      announce("Number confirmed")
    }
  }

  private var addAnother: (@MainActor () -> Void)? {
    let add: @MainActor () -> Void = { submit(.addAnother) }
    return taker.ifFirst(add)
  }

  private func submit(_ way: FoodTaker.Way) {
    guard let food = try? label.draft.food() else { return }
    submission.submit(
      taker, done: { label.finish() }, keep: { $0.put(food, way, with: $1) })
  }
}

/// The number as it is printed, typed by the person where it was not read right.
private struct FixNumberScreen: View {
  let label: LabelKeeper
  let done: @MainActor () -> Void
  @State private var unit: EnergyUnit
  @State private var typed = ""
  @State private var problem: String?
  @FocusState private var isTyping: Bool

  init(label: LabelKeeper, unit: EnergyUnit, done: @escaping @MainActor () -> Void) {
    self.label = label
    self.done = done
    _unit = State(initialValue: unit)
  }

  var body: some View {
    Page {
      VStack(alignment: .leading, spacing: 6) {
        CardNotes { Text("The label gives it in") }
        CardRows {
          ForEach(EnergyUnit.allCases, id: \.self) { choice in
            ChoiceRow(title: choice.name, isChosen: unit == choice) { unit = choice }
          }
        }
      }
      CardRows {
        FieldRow(
          label: unit.symbol, problem: problem, focus: { isTyping = true },
          field: {
            TextField("", text: $typed)
              .keyboardType(.numberPad)
              .focused($isTyping)
              .accessibilityIdentifier("label-number")
          })
      }
    }
    .footer("Done", action: take)
    .navigationTitle("Label number")
    .navigationBarTitleDisplayMode(.inline)
    .themed()
    .onAppear { isTyping = true }
  }

  private func take() {
    do throws(LabelProposal.CorrectionRefusal) {
      try label.draft.correct(typed, in: unit)
      done()
    } catch {
      let words = error.words(limit: label.proposal?.limit ?? .mostPerMeal, in: unit)
      problem = words
      announce(words)
    }
  }
}

extension MealDraft.Reason {
  fileprivate var words: String {
    switch self {
    case .noEnergyFound: "No energy figure was found on a label in this photo."
    case .unreadablePicture: "That photo couldn't be read."
    case .tookTooLong: "Reading the label took too long."
    }
  }
}

extension LabelProposal {
  /// What the read number is for.
  fileprivate var readTitle: String {
    guard basis == .per100, let servingSize else { return "Energy per serving" }
    return "Energy per \(servingSize.text)"
  }

  fileprivate var arrivalWords: String {
    let read = "Check the label. \(total.spoken(in: .kilojoules))"
    return needsChecking ? "\(read). Check this number." : read
  }
}

extension LabelProposal.Problem {
  fileprivate func words(for proposal: LabelProposal, in unit: EnergyUnit) -> String {
    switch self {
    case .tooHigh: "Fix the label number. \(proposal.limit.rangeWords(in: unit))"
    case .needsChecking: "Check this number against the packet."
    case .food(let refusal): refusal.words(in: unit)
    }
  }
}

extension LabelProposal.CorrectionRefusal {
  fileprivate func words(limit: Energy, in unit: EnergyUnit) -> String {
    switch self {
    case .figure(.missing): TypedMeal.EnergyProblem.missing.words(in: unit)
    case .figure(.notAllowed), .tooHigh: limit.rangeWords(in: unit)
    }
  }
}
