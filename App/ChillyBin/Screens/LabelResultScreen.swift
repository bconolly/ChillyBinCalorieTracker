import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// How the capture screen reads a photo of a label.
  @Entry var labelReader: any LabelTextReader = VisionLabelReader()
}

/// The photo of a label being read, then what was read, to be checked before it is kept.
struct LabelResultScreen: View {
  let taker: FoodTaker
  let label: LabelKeeper
  /// The bytes of the photo, which are not to be had once they have been used.
  let picture: Data
  /// Told when the bytes are no longer needed.
  let used: @MainActor () -> Void
  let retake: @MainActor () -> Void
  let typeIt: @MainActor () -> Void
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
        reading
      }
    }
    .task { await read() }
    .onChange(of: lock.lock.isCovered) { say(nil) }
  }

  /// Not while the lock covers the app, as what is read out says what was on the label.
  private func say(_ words: String?) {
    if let due = unsaid.say(words, isCovered: lock.lock.isCovered) { announce(due) }
  }

  private var reading: some View {
    VStack(spacing: 8) {
      Notice(words: Self.readingWords)
        .clipShape(.rect(cornerRadius: Theme.corner))
      typeItButton
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private func unread(_ reason: MealDraft.Reason) -> some View {
    VStack(spacing: 8) {
      Notice(words: reason.words)
        .clipShape(.rect(cornerRadius: Theme.corner))
      Button("Retake photo", action: retake)
        .buttonStyle(PrimaryButtonStyle())
      typeItButton
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private var typeItButton: some View {
    SecondButton(title: "Type it in", action: typeIt)
      .accessibilityIdentifier("captureTypeIt")
  }

  static let readingWords = "Reading the label"
  /// The longest side the photo is decoded at to be shown, which needs less than reading it.
  private static let shownSide = 2048

  private func read() async {
    guard label.draft.state == .analysing else { return }
    await label.read(picture)
    // Cancelled, so the bytes are needed to read it again.
    guard label.draft.state != .analysing else { return }
    if let proposal = label.proposal {
      say(proposal.arrivalWords)
      photo = await Self.photo(picture, cropped: label.crop)
    } else if case .unavailable(let reason) = label.draft.state {
      say(reason.words)
    }
    used()
  }

  /// The label cut out of the photo, and no bigger than is needed to show it.
  private static func photo(_ data: Data, cropped crop: LabelCrop) async -> UIImage? {
    let side = shownSide
    return await Task.detached(priority: .userInitiated) { () -> UIImage? in
      guard let whole = try? VisionLabelReader.picture(from: data, longestSide: side) else {
        return nil
      }
      let (width, height) = (Double(whole.width), Double(whole.height))
      let part = CGRect(
        x: crop.left * width, y: crop.top * height, width: crop.width * width,
        height: crop.height * height)
      return UIImage(cgImage: whole.cropping(to: part.integral) ?? whole)
    }.value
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
  @State private var saving = Saving()
  @State private var refusal: String?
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
    .footer(
      taker.saveTitle, isEnabled: proposal.problem == nil, addAnother: addAnother,
      action: { submit(.saveMeal) },
      above: { if let note { PinnedNote(words: note) } }
    )
    // What was said of the food as it was no longer stands.
    .onChange(of: proposal) {
      refusal = nil
      saving.clear()
    }
    // Refusals are read out where they are made.
    .onChange(of: note) { _, new in
      if let new, new != refusal { announce(new) }
    }
    .disabled(saving.isRunning)
    .heldWhile(saving.isRunning)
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
          "", text: Binding(get: { proposal.name }, set: { label.draft.rename($0) }),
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

  private var note: String? {
    LabelResultScreen.note(
      problem: proposal.problem.map { $0.words(for: proposal, in: unit) }, refusal: refusal,
      failure: saving.failureWords("Your choices are", again: taker.saveTitle))
  }

  private func submit(_ way: FoodTaker.Way) {
    guard let food = try? label.draft.food() else { return }
    saving.clear()
    // The draft is finished only once the food is saved or listed.
    refusal = taker.after { label.finish() }.put(food, way, with: saving)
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
