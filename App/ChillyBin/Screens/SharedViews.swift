import SwiftUI
import Tracking

/// Where a screen's save has got to.
@MainActor @Observable final class Saving {
  private(set) var isRunning = false
  private(set) var failed = false

  /// Takes away an earlier failure, for when what was wrong is something else.
  func clear() {
    failed = false
  }

  /// What to say once a save has failed, where `kept` says what is still on screen and `button`
  /// tries again. Nil when none has.
  func failureWords(_ kept: String, again button: String) -> String? {
    failed ? "That didn't save. \(kept) still here, so try \(button) again." : nil
  }

  /// Does nothing, and gives nil, while a save is running. `isRunning` stays on after a save
  /// that works, as the screen is then left.
  @discardableResult
  func start(_ save: @escaping @MainActor () async throws -> Void) -> Task<Void, Never>? {
    guard !isRunning else { return nil }
    clear()
    // Set before the task starts, so that a second tap finds the button off.
    isRunning = true
    return Task {
      do {
        try await save()
      } catch {
        failed = true
        isRunning = false
      }
    }
  }
}

/// The large title at the top of a screen.
struct ScreenTitle: View {
  let title: String
  var colours = Theme.Pair.body

  var body: some View {
    Text(title)
      .font(.largeTitle.bold())
      .foregroundStyle(colours.text.color)
      .keepsItsHeight()
      .accessibilityAddTraits(.isHeader)
  }
}

/// What is at the top of a screen, with the gear to Settings at its right where the screen is a
/// tab.
struct GearRow<Content: View>: View {
  var hasGear = true
  /// Given on Today, for the calendar button beside the gear.
  var openHistory: (@MainActor () -> Void)?
  @ViewBuilder let content: Content

  var body: some View {
    HStack(alignment: .top, spacing: 10) {
      content.frame(maxWidth: .infinity, alignment: .leading)
      if let openHistory {
        CornerButton(symbol: "calendar", label: "History", action: openHistory)
      }
      if hasGear {
        SettingsGear()
      }
    }
  }
}

/// A screen's title, with the gear level with it.
struct TitleRow: View {
  let title: String
  /// A smaller line under the title.
  var note: String?
  var hasGear = true
  var colours = Theme.Pair.body
  var openHistory: (@MainActor () -> Void)?

  var body: some View {
    GearRow(hasGear: hasGear, openHistory: openHistory) {
      VStack(alignment: .leading, spacing: 0) {
        ScreenTitle(title: title, colours: colours)
        if let note {
          Text(note)
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.mute.text.color)
            .keepsItsHeight()
        }
      }
    }
  }
}

/// Side by side, or one above the other when that is too wide.
struct SideBySide<Content: View>: View {
  let spacing: CGFloat
  @ViewBuilder let content: Content

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: spacing) { content }
      VStack(spacing: 0) { content }
    }
  }
}

/// The name of a food or meal as a heading, wrapping so that all of it can be read.
struct NameHeading: View {
  let name: String

  var body: some View {
    Text(name)
      .font(.title2.bold())
      .keepsItsHeight()
      .accessibilityAddTraits(.isHeader)
  }
}

/// Above and below what a `Page` holds.
private let pageInset: CGFloat = 8
/// At the sides of what a `Page` holds.
private let pageMargin: CGFloat = 16

extension View {
  /// The gear for a tab with no title to set it beside, where a `Page`'s title would have it.
  func cornerGear() -> some View {
    overlay(alignment: .topTrailing) {
      SettingsGear()
        .padding(.horizontal, pageMargin)
        .padding(.vertical, pageInset)
    }
  }
}

/// A screen that scrolls, laid out as the mockups are: cards and titles in line with each other.
/// The content is at least as tall as the screen, so that what can stretch in it takes the room
/// left over. What is `below` follows it.
struct Page<Content: View, Below: View>: View {
  private let spacing: CGFloat
  private let content: Content
  private let below: Below

  init(
    spacing: CGFloat = 14, @ViewBuilder content: () -> Content, @ViewBuilder below: () -> Below
  ) {
    self.spacing = spacing
    self.content = content()
    self.below = below()
  }

  var body: some View {
    GeometryReader { screen in
      ScrollView {
        VStack(alignment: .leading, spacing: spacing) {
          VStack(alignment: .leading, spacing: spacing) { content }
            .frame(
              maxWidth: .infinity, minHeight: max(screen.size.height - 2 * pageInset, 0),
              alignment: .topLeading)
          below
        }
        .padding(.horizontal, pageMargin)
        .padding(.vertical, pageInset)
        .scrollsWithoutPressing()
      }
    }
  }
}

extension View {
  /// For what a scroll view holds, so that a drag that scrolls presses nothing: see
  /// `ScrollCancelsPress`. Simpler ways do not do: a tap gesture misses short drags, a drag of
  /// high priority blocks quick swipes and wheels, and turning the content off drops the
  /// keyboard.
  func scrollsWithoutPressing() -> some View {
    gesture(ScrollCancelsPress())
  }
}

extension Page where Below == EmptyView {
  init(spacing: CGFloat = 14, @ViewBuilder content: () -> Content) {
    self.init(spacing: spacing, content: content) {}
  }
}

/// How far in from a card's edge its rows start.
private let cardInset: CGFloat = 16

/// A card of rows with a line between each. Each row sets its own size, with `cardRow`.
struct CardRows<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Group(subviews: content) { rows in
        ForEach(rows) { row in
          if row.id != rows.first?.id { Divider().overlay(Theme.line.color) }
          row
        }
      }
    }
    .padding(.leading, cardInset)
    .card()
  }
}

/// The text above or under a card, in line with its rows, at the smallest size the app uses.
struct CardNotes<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) { content }
      .font(.subheadline)
      .foregroundStyle(Theme.Pair.mute.text.color)
      .padding(.horizontal, cardInset)
      .keepsItsHeight()
  }
}

extension View {
  /// The size of a row on a card. It goes on a button's label, so that all of the row is tapped.
  func cardRow(minHeight: CGFloat = 52, verticalPadding: CGFloat = 10) -> some View {
    padding(.trailing, 12)
      // Only a row of more than one line is taller than its least height with this.
      .padding(.vertical, verticalPadding)
      .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
      .contentShape(.rect)
  }

  /// For what fills a row, to leave as much at its end as the card does at its start.
  func centredOnCard() -> some View {
    padding(.trailing, cardInset)
  }
}

/// A sheet with "Cancel" at the top.
struct CancellableSheet<Content: View>: View {
  /// False holds the sheet open, against a swipe too.
  var canCancel = true
  var ask: (@MainActor () -> Void)?
  @ViewBuilder let content: Content

  var body: some View {
    BarSheet(
      button: "Cancel", placement: .cancellationAction, isEnabled: canCancel, ask: ask
    ) { content }
  }
}

/// A sheet with a button at the top that closes it. Turned off, a swipe does not close it either.
struct BarSheet<Content: View>: View {
  let button: String
  let placement: ToolbarItemPlacement
  var isEnabled = true
  /// Given when closing would lose something: the button calls it and a swipe down does nothing.
  var ask: (@MainActor () -> Void)?
  @ViewBuilder let content: Content
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      content
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: placement) {
            Button(button) {
              if let ask { ask() } else { dismiss() }
            }
            .disabled(!isEnabled)
          }
        }
        .themed()
    }
    .interactiveDismissDisabled(!isEnabled || ask != nil)
  }
}

/// For when what is saved cannot be read.
struct OpenFailure: View {
  let what: String
  var note = "Nothing has been deleted."
  var button = "Try again"
  let retry: @MainActor () async -> Void

  var body: some View {
    VStack(spacing: 8) {
      Text(what).font(.headline)
      Text(note)
        .font(.subheadline)
        .foregroundStyle(Theme.Pair.mute.text.color)
    }
    .multilineTextAlignment(.center)
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .footer(button) { Task { await retry() } }
  }
}

/// The words of a link or plain button, in a space big enough to tap.
struct LinkWords: View {
  let title: String
  var colours = Theme.Pair.link

  var body: some View {
    Text(title)
      .foregroundStyle(colours.text.color)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(.rect)
  }
}

/// A row of a card that does something when tapped.
struct LinkRow: View {
  let title: String
  var minHeight: CGFloat = 52
  let action: @MainActor () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .foregroundStyle(Theme.Pair.linkOnCard.text.color)
        .multilineTextAlignment(.leading)
        .cardRow(minHeight: minHeight)
    }
  }
}

/// Minus and plus in one grey control, as in the mockups. `Stepper` is too short to tap.
struct StepControl: View {
  let lowerLabel: String
  let raiseLabel: String
  let canLower: Bool
  let canRaise: Bool
  /// Given -1 or 1.
  let step: @MainActor (Int) -> Void

  var body: some View {
    HStack(spacing: 0) {
      button(lowerLabel, "minus", -1, isEnabled: canLower)
      button(raiseLabel, "plus", 1, isEnabled: canRaise)
    }
    // Without it a tap anywhere on the row would press both.
    .buttonStyle(.plain)
    .foregroundStyle(Theme.Pair.body.text.color)
    .background {
      RoundedRectangle(cornerRadius: 8).fill(Theme.surface.color).padding(.vertical, 5)
    }
    .overlay {
      Rectangle().fill(Theme.Pair.mute.text.color).frame(width: 1).padding(.vertical, 13)
    }
  }

  private func button(_ label: String, _ image: String, _ steps: Int, isEnabled: Bool)
    -> some View
  {
    Button {
      step(steps)
    } label: {
      Image(systemName: image)
        // Capped, so that the sign stays inside the button at the largest text.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: 47, height: 44)
        .contentShape(.rect)
        .opacity(isEnabled ? 1 : 0.35)
    }
    .accessibilityLabel(label)
    .disabled(!isEnabled)
  }
}

/// A count on a card, changed with minus and plus.
struct CountRow: View {
  let label: String
  /// A smaller line under the name.
  var note: String?
  let count: String
  let lowerLabel: String
  let raiseLabel: String
  let canLower: Bool
  let canRaise: Bool
  /// What is read out for the row, where its words as shown would not do.
  var spoken: String?
  /// The most lines the name is shown on, where it is to be cut.
  var nameLines: Int?
  /// Where the row is of a food that can be opened, by its name.
  var open: (@MainActor () -> Void)?
  /// Given -1 or 1.
  let step: @MainActor (Int) -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    let words = spoken ?? [label, count, note].compactMap(\.self).joined(separator: ", ")
    let name = NameAndNote(name: label, note: note ?? "", nameLines: nameLines)
    layout {
      // The words of the row are said once: by the name where it opens, and else by the count.
      if let open {
        name.opening(saying: words, open)
      } else {
        name.accessibilityHidden(true)
      }
      Text(count)
        .bold()
        .accessibilityLabel(words)
        .accessibilityHidden(open != nil)
      StepControl(
        lowerLabel: lowerLabel, raiseLabel: raiseLabel, canLower: canLower, canRaise: canRaise,
        step: step)
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .cardRow(verticalPadding: 4)
  }
}

/// A row of a card that is one of several to choose from, ticked when chosen.
struct ChoiceRow: View {
  let title: String
  let isChosen: Bool
  let choose: @MainActor () -> Void

  var body: some View {
    Button(action: choose) {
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
}

/// A name and its field on a card, which is tapped anywhere to type, with what is wrong under it.
struct FieldRow<Field: View>: View {
  let label: String
  var problem: String?
  let focus: @MainActor () -> Void
  @ViewBuilder let field: Field
  @ScaledMetric private var labelWidth: CGFloat = 84
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    VStack(alignment: .leading, spacing: 0) {
      layout {
        Text(label)
          .frame(minWidth: labelWidth, alignment: .leading)
          .accessibilityHidden(true)
        field
          .accessibilityLabel(label)
          .accessibilityHint(problem ?? "")
          .frame(minHeight: 52)
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .contentShape(.rect)
      .onTapGesture(perform: focus)
      if let problem {
        Text(problem)
          .font(.subheadline)
          .foregroundStyle(Theme.Pair.problem.text.color)
          .padding(.bottom, 8)
      }
    }
    .padding(.trailing, 12)
  }
}

/// A name and its value on a card. It is read as one, so the value is never cut from its name.
struct DetailRow: View {
  let label: String
  let value: String
  /// A smaller line under the name.
  var note: String?
  /// Shown in the link colour with a mark, to say that it can be changed by tapping.
  var canPick = false
  /// What is read out for the value, where that differs from what is shown.
  var spokenValue: String?
  /// A smaller line under the value, which `spokenValue` is to include.
  var valueNote: String?
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    let pair: Theme.Pair = canPick ? .linkOnCard : .bodyOnCard
    layout {
      VStack(alignment: .leading, spacing: 0) {
        Text(label)
          .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
        if let note {
          Text(note)
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.muteOnCard.text.color)
        }
      }
      VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
        HStack(spacing: 6) {
          Text(value)
          if canPick {
            Image(systemName: "chevron.up.chevron.down").imageScale(.small)
          }
        }
        .foregroundStyle(pair.text.color)
        if let valueNote {
          Text(valueNote)
            .font(.subheadline)
            .foregroundStyle(Theme.Pair.muteOnCard.text.color)
        }
      }
      .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
    }
    .cardRow()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spokenRow)
  }

  private var spokenRow: String {
    let row = Self.spoken(label, spokenValue ?? value)
    return note.map { Self.spoken(row, $0) } ?? row
  }

  /// How a row is read out, also by a control that holds one.
  nonisolated static func spoken(_ label: String, _ value: String) -> String {
    "\(label), \(value)"
  }
}

/// A logged meal as a row of a card. On Today it is headed by its type with its name below.
/// Where one is picked to log again it has no type, as the new meal gets one of its own.
struct MealRow: View {
  let meal: Meal
  let unit: EnergyUnit
  var showsType = false
  var hasChevron = false
  let action: @MainActor () -> Void

  var body: some View {
    FigureRow(
      name: showsType ? meal.type.name : meal.name, note: showsType ? meal.name : "",
      figure: meal.energy.text(in: unit), hasChevron: hasChevron, action: action
    )
    .accessibilityLabel(spoken)
  }

  private var spoken: String {
    let said = "\(meal.name), \(meal.energy.spoken(in: unit))"
    return showsType ? "\(meal.type.name), \(said)" : said
  }
}

extension View {
  /// For a screen pushed in a sheet, while it saves. Leaving then would have the save close
  /// whatever was opened next.
  func heldWhile(_ isSaving: Bool) -> some View {
    navigationBarBackButtonHidden(isSaving).interactiveDismissDisabled(isSaving)
  }
}

extension View {
  /// For a pushed screen with changes not yet kept: "Cancel" takes the place of the way back and
  /// asks first, and a swipe back does nothing.
  func asksBeforeLeaving(_ hasChanges: Bool, isSaving: Bool = false) -> some View {
    modifier(LeaveQuestion(hasChanges: hasChanges, isSaving: isSaving))
  }
}

private struct LeaveQuestion: ViewModifier {
  let hasChanges: Bool
  let isSaving: Bool
  @State private var isAsking = false
  @Environment(\.dismiss) private var dismiss

  func body(content: Content) -> some View {
    content
      .heldWhile(isSaving || hasChanges)
      .toolbar {
        if hasChanges {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { isAsking = true }.disabled(isSaving)
          }
        }
      }
      .alert("Discard your changes?", isPresented: $isAsking) {
        Button("Discard changes", role: .destructive) { dismiss() }
        Button("Keep editing", role: .cancel) {}
      } message: {
        Text("They have not been saved.")
      }
  }
}

/// A card's row that opens something, with a figure at its end.
struct FigureRow: View {
  let name: String
  let note: String
  /// Nil where there is none to show.
  let figure: String?
  var hasChevron = false
  let action: @MainActor () -> Void
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout = typeSize.rowLayout
    Button(action: action) {
      layout {
        NameAndNote(name: name, note: note)
        // Left out when empty, so that it takes no spacing.
        if figure != nil || hasChevron {
          HStack(spacing: 6) {
            if let figure { Text(figure) }
            if hasChevron { RowChevron() }
          }
        }
      }
      .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
      .cardRow()
    }
    .buttonStyle(.plain)
  }
}

/// Says that a row opens something. VoiceOver says the row is a button.
private struct RowChevron: View {
  var body: some View {
    Image(systemName: "chevron.right")
      .font(.footnote.weight(.semibold))
      .foregroundStyle(Theme.Pair.muteOnCard.text.color)
      .accessibilityHidden(true)
  }
}

/// A name with a smaller line under it, filling the width of a button's row.
struct NameAndNote: View {
  let name: String
  let note: String
  var noteColours = Theme.Pair.muteOnCard
  /// The most lines the name is shown on, where it is to be cut.
  var nameLines: Int?
  /// Marks a name that opens its food.
  var hasChevron = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(name).cutName(after: nameLines)
        if hasChevron { RowChevron() }
      }
      if !note.isEmpty {
        Text(note)
          .font(.subheadline)
          .foregroundStyle(noteColours.text.color)
      }
    }
    // A button centres lines that wrap unless told otherwise.
    .multilineTextAlignment(.leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension NameAndNote {
  /// The name on a food's row as the button that opens the food, saying the words of the row.
  func opening(saying words: String, _ open: @escaping @MainActor () -> Void) -> some View {
    var marked = self
    marked.hasChevron = true
    return Button(action: open) {
      marked.frame(minHeight: 44).contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(words)
    .accessibilityHint("Opens the food, to change it")
  }
}

/// Ends a long name with an ellipsis after `lines`, except at the accessibility text sizes, where
/// too little of it would be left.
private struct CutName: ViewModifier {
  let lines: Int?
  @Environment(\.dynamicTypeSize) private var typeSize

  func body(content: Content) -> some View {
    content
      .lineLimit(typeSize.isAccessibilitySize ? nil : lines)
      .truncationMode(.tail)
  }
}

extension View {
  fileprivate func cutName(after lines: Int?) -> some View {
    modifier(CutName(lines: lines))
  }
}

/// A short line in the middle of what is pinned above a button, such as why it did not work.
struct PinnedNote: View {
  let words: String

  var body: some View {
    Text(words)
      .font(.subheadline)
      .multilineTextAlignment(.center)
      .keepsItsHeight()
  }
}

/// Words where the camera's view or its photo would be, which scroll where large text does not
/// fit.
struct Notice: View {
  let words: String
  /// A smaller line under the words.
  var note: String?

  var body: some View {
    GeometryReader { space in
      ScrollView {
        VStack(spacing: 4) {
          Text(words)
          if let note { Text(note).font(.subheadline) }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.Pair.field.text.color)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: space.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .background(Theme.Pair.field.background.color)
  }
}

/// The large figure of an energy, with its unit.
struct EnergyFigure: View {
  let energy: Energy
  let unit: EnergyUnit
  /// Read out before the figure, to say what it is.
  var lead: String?
  @ScaledMetric private var size: CGFloat = 56

  var body: some View {
    // Capped, as it may be pinned and must leave room for the rest.
    let number = Text(energy.figureText(in: unit))
      .font(.system(size: min(size, 80), weight: .bold))
    let spoken = energy.spoken(in: unit)
    Text("\(number) \(unit.symbol)")
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .keepsItsHeight()
      .accessibilityLabel(lead.map { DetailRow.spoken($0, spoken) } ?? spoken)
  }
}
