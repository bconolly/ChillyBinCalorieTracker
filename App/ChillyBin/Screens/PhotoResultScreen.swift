import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// What finds the foods in the capture screen's photo of a meal.
  @Entry var foodRecogniser: any FoodRecogniser = OnDeviceFoodRecogniser()
  /// What says which food one of them is, where its name gives only its kind.
  @Entry var foodChooser: any FoodChooser = OnDeviceFoodChooser()
}

/// The photo of a meal being checked, then the foods found in it, to be looked over before they
/// are kept. A photo that turns out to be of a label is left to the label's screen.
struct PhotoResultScreen: View {
  let taker: FoodTaker
  let photo: PhotoKeeper
  let label: LabelKeeper
  let taken: TakenPhoto
  /// The photo as it is shown, which is held only in memory and goes with this screen.
  @State private var image: UIImage?
  /// What was found, until it can be read out.
  @State private var unsaid = HeldWords()
  @State private var submission = Submission()
  @State private var opened: Opened?
  @Environment(AppLockKeeper.self) private var lock
  @Environment(\.dynamicTypeSize) private var typeSize

  static let checkingWords = "Checking photo"
  /// Shown while a photo takes the phone a while.
  static let momentWords = "This can take a moment."
  private static let estimateWords = "An estimate from your photo. Change any portion."
  /// The longest side the photo is decoded at, enough to fill its box on the largest phone.
  private static let shownSide = 1600
  /// The same while the photo is checked, so that nothing moves far. Low enough that the foot
  /// does not cover the meal's type under an ordinary meal.
  private static let photoHeight: CGFloat = 150
  /// So that the foods of an ordinary meal and its type fit on one screen. The food's own screen
  /// shows all of a name.
  private static let nameLines = 2

  private var unit: EnergyUnit { taker.model.unit }

  var body: some View {
    // Not a `Group`, which would start the task again with each thing shown.
    ZStack {
      if let rows = photo.rows {
        result(rows)
      } else if case .unavailable(let reason) = photo.draft.state {
        unread(reason)
      } else {
        Self.checking(image, taker: taker)
      }
    }
    .navigationDestination(item: $opened) { screen(for: $0) }
    .task { await read() }
    .onChange(of: lock.lock.isCovered) { unsaid.readOut(nil, behind: lock) }
  }

  private func read() async {
    guard photo.draft.state == .analysing else { return }
    if image == nil { image = await UIImage.shown(taken.picture, longestSide: Self.shownSide) }
    // Cancelled, or a label, which its own screen reads.
    guard let isLabel = try? await label.showsPanel(taken.picture), !isLabel else { return }
    await photo.read(taken.picture)
    // Cancelled, so the bytes are needed to check it again.
    guard photo.draft.state != .analysing else { return }
    if photo.rows != nil {
      unsaid.readOut(Self.arrivalWords(total: spokenTotal, problem: problem), behind: lock)
    } else if case .unavailable(let reason) = photo.draft.state {
      unsaid.readOut(reason.spoken, behind: lock)
    }
    taken.used()
  }

  /// What is read out when the foods arrive.
  static func arrivalWords(total: String, problem: String?) -> String {
    ["Check your meal", total, problem].compactMap(\.self).joined(separator: ". ")
  }

  /// What is read out when a food is taken out, with what the screen says where none is left.
  static func removalWords(_ name: String, left reason: PhotoMeal.Reason?) -> String {
    ["Removed \(name)", reason?.spoken].compactMap(\.self).joined(separator: ". ")
  }

  private var spokenTotal: String { "About \(photo.total.spoken(in: unit))" }

  private var spokenHeading: String { "\(spokenTotal). \(Self.estimateWords)" }

  private static func box(_ image: UIImage?, height: CGFloat) -> some View {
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
      // There is no photo to speak of until it arrives.
      .accessibilityHidden(image == nil)
  }

  /// While a photo is checked, and before it arrives, when there is no `image` of it.
  static func checking(_ image: UIImage?, taker: FoodTaker) -> some View {
    Page(spacing: 12) {
      box(image, height: photoHeight)
      TitleRow(title: checkingWords, note: momentWords, hasGear: false, colours: .mute)
      PlaceholderRows(isFirst: taker.isFirst)
    }
    .footer(taker.saveTitle, isEnabled: false) {}
  }

  private func result(_ rows: [PhotoMeal.Row]) -> some View {
    Page(spacing: 12) {
      Self.box(image, height: Self.photoHeight)
      TitleRow(
        title: "About \(photo.total.text(in: unit))", note: Self.estimateWords, hasGear: false
      )
      .accessibilityElement(children: .combine)
      .accessibilityLabel(spokenHeading)
      .accessibilityIdentifier("photo-total")
      CardRows {
        ForEach(rows) { foodRow($0) }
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

  @ViewBuilder private func foodRow(_ row: PhotoMeal.Row) -> some View {
    if let portion = row.portion {
      // One row of the card, so that nothing divides a food from its other choices.
      VStack(alignment: .leading, spacing: 0) {
        countRow(row, portion)
        if !row.otherChoices.isEmpty {
          OtherChoices(food: row.name, choices: row.otherChoices) { take($0, for: row.id) }
        }
      }
    } else {
      unlistedRow(row)
    }
  }

  private func countRow(_ row: PhotoMeal.Row, _ portion: Portion) -> some View {
    // The names are the food list's, or were seen in the photo, and are shown as they are.
    CountRow(
      label: row.name, note: "About \(portion.energy.text(in: unit))",
      count: portion.shortAmountText, lowerLabel: "Less \(row.name)",
      raiseLabel: "More \(row.name)", canLower: row.canLower, canRaise: row.canRaise,
      spoken: spoken(row, portion), nameLines: Self.nameLines,
      open: { opened = Opened(row: row, isChoosing: false) }, step: { step(row.id, $0) })
  }

  /// What is read out for a food's row.
  private func spoken(_ row: PhotoMeal.Row, _ portion: Portion) -> String {
    "\(row.name), \(portion.shortAmountText), about \(portion.energy.spoken(in: unit))"
  }

  private func unlistedRow(_ row: PhotoMeal.Row) -> some View {
    // Built first, as a literal would be looked up as words to translate.
    let spoken = "\(row.name), not in the food list"
    let chooser = "Choose a food for \(row.name)"
    let layout = typeSize.rowLayout
    return layout {
      NameAndNote(
        name: row.name, note: "Not in the food list", noteColours: .problem,
        nameLines: Self.nameLines
      )
      .opening(saying: spoken) { opened = Opened(row: row, isChoosing: false) }
      Button {
        opened = Opened(row: row, isChoosing: true)
      } label: {
        LinkWords(title: "Choose a food", colours: .linkOnCard)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(chooser)
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .cardRow(verticalPadding: 4)
  }

  @ViewBuilder private func screen(for opened: Opened) -> some View {
    let row = opened.row
    Group {
      if opened.isChoosing {
        ChooseFoodScreen(seen: row.seenName, library: photo.library, unit: unit) { food in
          close { $0.choose(food, for: row.id) }
        }
      } else {
        PhotoFoodScreen(
          row: row, library: photo.library, unit: unit,
          done: { portion in close { $0.set(portion, for: row.id) } },
          choose: { food in close { $0.choose(food, for: row.id) } },
          remove: { remove(row) })
      }
    }
    .toolbar(.hidden, for: .tabBar)
  }

  /// Makes a change to the meal and goes back to it.
  private func close(_ change: (inout PhotoMeal) -> Void) {
    change(&photo.draft)
    opened = nil
  }

  private func remove(_ row: PhotoMeal.Row) {
    close { $0.remove(row.id) }
    // With no food left there is no foot to see the change, and another photo may follow.
    submission.clear()
    let left: PhotoMeal.Reason? =
      if case .unavailable(let reason) = photo.draft.state { reason } else { nil }
    announce(Self.removalWords(row.name, left: left))
  }

  private var problem: String? { photo.draft.problem?.words(in: unit) }

  private func step(_ id: PhotoMeal.Row.ID, _ steps: Int) {
    if steps > 0 { photo.draft.raise(id) } else { photo.draft.lower(id) }
    guard let row = photo.rows?.first(where: { $0.id == id }), let portion = row.portion else {
      return
    }
    announce("\(portion.shortAmountText), about \(portion.energy.spoken(in: unit))")
  }

  private func take(_ choice: PhotoMeal.Choice, for id: PhotoMeal.Row.ID) {
    photo.draft.take(choice, for: id)
    guard let row = photo.rows?.first(where: { $0.id == id }), let portion = row.portion else {
      return
    }
    announce(spoken(row, portion))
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
        Self.box(image, height: 235)
        VStack(alignment: .leading, spacing: 0) {
          Text(reason.title)
            .font(.title2.bold())
            .keepsItsHeight()
            .accessibilityAddTraits(.isHeader)
          Text(reason.words).keepsItsHeight()
        }
      }
      Button("Type it in", action: taken.typeIt)
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier("captureTypeIt")
        .padding(.horizontal, 16)
      SecondButton(title: "Retake photo", isFilled: true, action: taken.retake)
        .padding(.horizontal, 16)
    }
    .padding(.bottom, 8)
  }
}

/// The other foods one of the photo may be, each a button that makes it that one.
private struct OtherChoices: View {
  /// The name of the food as it is now.
  let food: String
  let choices: [PhotoMeal.Choice]
  let take: @MainActor (PhotoMeal.Choice) -> Void

  var body: some View {
    FlowLayout {
      Text("Or is it")
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.muteOnCard.text.color)
      ForEach(choices) { pill($0) }
    }
    .cardRow(minHeight: 44, verticalPadding: 6)
  }

  private func pill(_ choice: PhotoMeal.Choice) -> some View {
    // Built first, as a literal would be looked up as words to translate.
    let spoken = "Change \(food) to \(choice.name)"
    // Rounded to a pill at its least height, and still sound where its name takes more lines.
    let shape = RoundedRectangle(cornerRadius: 22)
    return Button {
      take(choice)
    } label: {
      Text(choice.name)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minWidth: 44, minHeight: 44)
        .foregroundStyle(Theme.Pair.tinted.text.color)
        .background(Theme.Pair.tinted.background.color, in: shape)
        .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(spoken)
  }
}

/// A food of the photo that is open: its own screen, or the search for what it is. The row is as
/// it was opened.
private struct Opened: Hashable {
  let row: PhotoMeal.Row
  let isChoosing: Bool

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.row.id == rhs.row.id && lhs.isChoosing == rhs.isChoosing
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(row.id)
    hasher.combine(isChoosing)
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
    case .allRemoved: "No foods left"
    }
  }

  fileprivate var spoken: String { "\(title). \(words)" }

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
