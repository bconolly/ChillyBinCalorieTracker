import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// What finds the foods in the capture screen's photo of a meal.
  @Entry var foodRecogniser: any FoodRecogniser = OnDeviceFoodRecogniser()
}

/// The photo of a meal being checked, then the foods found in it, to be looked over before they
/// are kept.
struct PhotoResultScreen: View {
  let taker: FoodTaker
  let photo: PhotoKeeper
  /// The bytes of the photo, which are not to be had once they have been used.
  let picture: Data
  /// Told when the bytes are no longer needed.
  let used: @MainActor () -> Void
  let retake: @MainActor () -> Void
  let typeIt: @MainActor () -> Void
  /// The photo as it is shown, which is held only in memory and goes with this screen.
  @State private var image: UIImage?
  /// What was found, until it can be read out.
  @State private var unsaid = HeldWords()
  @State private var submission = Submission()
  @Environment(AppLockKeeper.self) private var lock

  static let checkingWords = "Checking photo"
  /// The longest side the photo is decoded at, enough to fill its box on the largest phone.
  private static let shownSide = 1600

  private var unit: EnergyUnit { taker.model.unit }

  var body: some View {
    // Not a `Group`, which would start the task again with each thing shown.
    ZStack {
      if let rows = photo.rows {
        result(rows)
      } else if case .unavailable(let reason) = photo.draft.state {
        unread(reason)
      } else {
        checking
      }
    }
    .task { await read() }
    .onChange(of: lock.lock.isCovered) { say(nil) }
  }

  /// Not while the lock covers the app, as what is read out says what was eaten.
  private func say(_ words: String?) {
    if let due = unsaid.say(words, isCovered: lock.lock.isCovered) { announce(due) }
  }

  private func read() async {
    guard photo.draft.state == .analysing else { return }
    if image == nil { image = await UIImage.shown(picture, longestSide: Self.shownSide) }
    await photo.read(picture)
    // Cancelled, so the bytes are needed to check it again.
    guard photo.draft.state != .analysing else { return }
    if photo.rows != nil {
      say("Check your meal. \(spokenTotal)")
    } else if case .unavailable(let reason) = photo.draft.state {
      say("\(reason.title). \(reason.words)")
    }
    used()
  }

  private var spokenTotal: String { "About \(photo.total.spoken(in: unit))" }

  private func box(height: CGFloat) -> some View {
    Theme.line.color
      .frame(maxWidth: .infinity)
      .frame(height: height)
      .overlay {
        if let image { Image(uiImage: image).resizable().scaledToFill() }
      }
      .clipShape(.rect(cornerRadius: Theme.corner))
      .accessibilityElement()
      .accessibilityLabel("Photo of your meal")
      .accessibilityAddTraits(.isImage)
  }

  private var checking: some View {
    Page(spacing: 12) {
      box(height: 170)
      heading(Self.checkingWords, note: "This can take a moment.", colour: .mute)
      PlaceholderRows(isFirst: taker.isFirst)
    }
    .footer(taker.saveTitle, isEnabled: false) {}
  }

  private func heading(_ title: String, note: String, colour: Theme.Pair) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .font(.largeTitle.bold())
        .foregroundStyle(colour.text.color)
        .keepsItsHeight()
        .accessibilityAddTraits(.isHeader)
      Text(note)
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.mute.text.color)
        .keepsItsHeight()
    }
  }

  private func result(_ rows: [PhotoMeal.Row]) -> some View {
    Page(spacing: 12) {
      box(height: 170)
      heading(
        "About \(photo.total.text(in: unit))",
        note: "An estimate from your photo. Change any portion.", colour: .body
      )
      .accessibilityElement(children: .combine)
      .accessibilityLabel("\(spokenTotal). An estimate from your photo. Change any portion.")
      .accessibilityIdentifier("photo-total")
      CardRows {
        ForEach(rows) { row in
          PhotoFoodRow(row: row, unit: unit) { step(row.id, $0) }
        }
        if taker.isFirst {
          LinkRow(title: "Add another food") { submit(.addAnother) }
        }
      }
      if taker.isFirst {
        CardRows { MealTypeRow(type: taker.builder.type) }
      }
    }
    .checkedFooter(
      taker, submission, problem: problem, shown: rows, save: { submit(.saveMeal) })
  }

  private var problem: String? { photo.draft.problem?.words(in: unit) }

  private func step(_ id: PhotoMeal.Row.ID, _ steps: Int) {
    if steps > 0 { photo.draft.raise(id) } else { photo.draft.lower(id) }
    guard let row = photo.rows?.first(where: { $0.id == id }), let portion = row.portion else {
      return
    }
    announce("\(portion.shortAmountText), about \(portion.energy.spoken(in: unit))")
  }

  private func submit(_ way: FoodTaker.Way) {
    // Refused in the words already above the button.
    guard let foods = try? photo.draft.foods() else {
      if let problem { announce(problem) }
      return
    }
    submission.submit(
      taker, done: { photo.finish() }, keep: { $0.put(foods, way, with: $1) })
  }

  private func unread(_ reason: PhotoMeal.Reason) -> some View {
    VStack(spacing: 8) {
      Page(spacing: 12) {
        box(height: 235)
        VStack(alignment: .leading, spacing: 0) {
          Text(reason.title)
            .font(.title2.bold())
            .keepsItsHeight()
            .accessibilityAddTraits(.isHeader)
          Text(reason.words).keepsItsHeight()
        }
      }
      Button("Type it in", action: typeIt)
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier("captureTypeIt")
        .padding(.horizontal, 16)
      SecondButton(title: "Retake photo", isFilled: true, action: retake)
        .padding(.horizontal, 16)
    }
    .padding(.bottom, 8)
  }
}

/// One food of the photo: its name and energy, and its amount with minus and plus.
private struct PhotoFoodRow: View {
  let row: PhotoMeal.Row
  let unit: EnergyUnit
  /// Given -1 or 1.
  let step: @MainActor (Int) -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    layout {
      VStack(alignment: .leading, spacing: 0) {
        Text(verbatim: row.name)
        Text(row.energy.map { "About \($0.text(in: unit))" } ?? "Not in the food list")
          .font(.subheadline)
          .foregroundStyle(
            (row.energy == nil ? Theme.Pair.problem : Theme.Pair.muteOnCard).text.color)
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: spoken))
      .accessibilityIdentifier("photo-food")
      if let portion = row.portion {
        HStack(spacing: 10) {
          Text(verbatim: portion.shortAmountText)
            .bold()
            .accessibilityHidden(true)
          StepControl(
            lowerLabel: "Less \(row.name)", raiseLabel: "More \(row.name)",
            canLower: row.canLower, canRaise: row.canRaise, step: step)
        }
      }
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .cardRow(verticalPadding: 4)
  }

  private var spoken: String {
    guard let portion = row.portion else { return "\(row.name), not in the food list" }
    return "\(row.name), \(portion.shortAmountText), about \(portion.energy.spoken(in: unit))"
  }
}

/// Grey shapes where the foods will be, so that nothing moves far when they arrive.
private struct PlaceholderRows: View {
  let isFirst: Bool

  var body: some View {
    VStack(spacing: 12) {
      CardRows {
        ForEach(0..<4, id: \.self) { _ in
          HStack {
            VStack(alignment: .leading, spacing: 8) {
              bar(width: 90, height: 16)
              bar(width: 80, height: 12)
            }
            Spacer()
            bar(width: 142, height: 34)
          }
          .cardRow()
        }
        if isFirst {
          bar(width: 140, height: 16).cardRow()
        }
      }
      if isFirst {
        CardRows {
          HStack {
            bar(width: 44, height: 16)
            Spacer()
            bar(width: 76, height: 16)
          }
          .cardRow()
        }
      }
    }
    .accessibilityHidden(true)
  }

  private func bar(width: CGFloat, height: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 6)
      .fill(Theme.line.color)
      .frame(width: width, height: height)
  }
}

extension PhotoMeal.Reason {
  fileprivate var title: String {
    switch self {
    case .noFoodFound: "Food not recognised"
    case .unreadablePicture: "That photo couldn't be read"
    case .tookTooLong: "Checking the photo took too long"
    case .notAvailable: "Photos can't be checked just now"
    }
  }

  fileprivate var words: String {
    self == .notAvailable
      ? "Type in what you ate." : "Type in what you ate, or take another photo."
  }
}

extension PhotoMeal.Problem {
  fileprivate func words(in unit: EnergyUnit) -> String {
    switch self {
    case .notInFoodList(let name): "Choose a food for \(name), or remove it."
    case .food(let refusal): refusal.words(in: unit)
    case .meal(let refusal): refusal.words
    }
  }
}
