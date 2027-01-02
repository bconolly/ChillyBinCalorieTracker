import SwiftUI
import Tracking

extension SavedMeal.Refusal {
  /// `unit` is the one energy is shown in.
  func words(in unit: EnergyUnit) -> String {
    switch self {
    // A saved meal's name is shorter than a food's.
    case .name(.nameTooLong): "Use \(Rules.longestSavedMealName) characters or fewer."
    case .name(let refusal): refusal.words(in: unit)
    case .foods(let refusal): refusal.words
    case .full: Self.fullWords
    }
  }
}

/// On an opened meal: keeps its foods under a name, or says that they are kept.
struct SaveToMyMeals: View {
  let model: TodayModel
  let meal: Meal
  @State private var list: SavedMealList?
  @State private var name: String
  @State private var saving = Saving()
  /// One for the screen, so that a second tap keeps nothing more.
  @State private var id = UUID()
  @State private var kept: KeptMeal?
  @State private var problem: String?
  @Environment(AppLockKeeper.self) private var lock

  init(model: TodayModel, meal: Meal) {
    self.model = model
    self.meal = meal
    _name = State(initialValue: SavedMeal.suggestedName(for: meal.foods))
  }

  var body: some View {
    // A view is there before the list is read, as nothing would start the read otherwise.
    VStack(alignment: .leading, spacing: 6) {
      if let list {
        if let words = keptWords(list) {
          CardRows { keptRow(words) }
        } else if list.isUnreadable {
          DayNotes(notes: [list.note].compactMap(\.self))
        } else {
          CardRows {
            saveRow
            SavedMealNameRow(name: $name, problem: problem)
          }
          .disabled(saving.isRunning)
        }
      }
    }
    .task { list = await model.savedMeals() }
  }

  /// Nil while its foods are not kept.
  private func keptWords(_ list: SavedMealList) -> String? {
    if case .added? = kept { return "Saved to my meals" }
    let old = kept?.saved ?? list.keeping(meal.foods)
    return old.map { "Already in my meals as \($0.name)" }
  }

  private var saveRow: some View {
    Button(action: keep) {
      star("star", "Save to my meals", colours: .linkOnCard)
    }
    .buttonStyle(.plain)
  }

  private func keptRow(_ words: String) -> some View {
    star("star.fill", words, colours: .bodyOnCard)
      .accessibilityElement(children: .combine)
  }

  private func star(_ symbol: String, _ words: String, colours: Theme.Pair) -> some View {
    HStack(spacing: 10) {
      Image(systemName: symbol)
        .foregroundStyle(Theme.Pair.linkOnCard.text.color)
        .accessibilityHidden(true)
      Text(words)
        .foregroundStyle(colours.text.color)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .cardRow()
  }

  private func keep() {
    problem = nil
    saving.start {
      do {
        let result = try await model.keep(meal, as: name, id: id)
        kept = result
        if let list, let words = keptWords(list) { say(words) }
      } catch {
        let words =
          (error as? SavedMeal.Refusal)?.words(in: model.unit)
          ?? "That didn't save. Try Save to my meals again."
        problem = words
        say(words)
        // So that it can be tried again.
        throw error
      }
    }
  }

  private func say(_ words: String) {
    announce(words, unlessCoveredBy: lock)
  }
}

/// The name a meal is kept under, as it is typed.
private struct SavedMealNameRow: View {
  @Binding var name: String
  var problem: String?
  @FocusState private var isNaming: Bool

  var body: some View {
    FieldRow(
      label: "Name", problem: problem, focus: { isNaming = true },
      field: {
        TextField("", text: $name)
          .focused($isNaming)
      })
  }
}

/// A saved meal with the button that adds it. Where `open` is given, its words open it.
struct SavedMealRow: View {
  let saved: SavedMeal
  let unit: EnergyUnit
  var open: (@MainActor () -> Void)?
  let add: @MainActor () -> Void
  @Environment(\.dynamicTypeSize) private var typeSize
  /// More than the 44 a finger needs, as a sheet floating at part of the screen's height, which
  /// the panel is, is drawn at about 0.96 of its size.
  private let plusSide: CGFloat = 46

  var body: some View {
    HStack(spacing: 8) {
      words
      Button(action: add) {
        Image(systemName: "plus")
          .font(.headline)
          .foregroundStyle(Theme.Pair.tinted.text.color)
          .frame(minWidth: plusSide, minHeight: plusSide)
          .background(Theme.Pair.tinted.background.color, in: .circle)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Add \(saved.name), \(saved.energy.spoken(in: unit))")
    }
    .foregroundStyle(Theme.Pair.bodyOnCard.text.color)
    .cardRow(verticalPadding: 4)
  }

  @ViewBuilder private var words: some View {
    let layout = typeSize.rowLayout
    let shown = layout {
      NameAndNote(name: saved.name, note: saved.foodsNote ?? "")
      Text(saved.energy.text(in: unit))
    }
    .frame(minHeight: 44)
    .contentShape(.rect)
    if let open {
      Button(action: open) { shown }
        .buttonStyle(.plain)
        .accessibilityLabel(
          [saved.name, saved.foodsNote, saved.energy.spoken(in: unit)].compactMap(\.self)
            .joined(separator: ", ")
        )
        .accessibilityHint("Rename or remove")
        .accessibilityIdentifier("saved-meal")
    } else {
      // The button says the name and the energy. The words are never hidden, as the button's
      // accessibility frame would then grow to the whole row.
      shown
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(saved.foodsNote ?? saved.name)
    }
  }
}

/// The latest used saved meals, as "Log a meal" starts with them. Nothing where none is saved.
struct SavedMealsSection: View {
  let list: SavedMealList
  let unit: EnergyUnit
  let add: @MainActor (SavedMeal) -> Void
  let seeAll: @MainActor () -> Void

  var body: some View {
    if !list.all.isEmpty || list.note != nil {
      VStack(alignment: .leading, spacing: 6) {
        if !list.all.isEmpty {
          CardNotes { Text("Saved meals").accessibilityAddTraits(.isHeader) }
          CardRows {
            ForEach(list.onPanel) { saved in
              SavedMealRow(saved: saved, unit: unit) { add(saved) }
            }
            // The way to rename and remove, so it is there when all are shown too.
            LinkRow(title: list.seeAll.map { "See all \($0)" } ?? "Edit my meals", action: seeAll)
          }
        }
        DayNotes(notes: [list.note].compactMap(\.self))
      }
    }
  }
}

/// Every saved meal, each to be added, renamed or removed.
struct SavedMealsScreen: View {
  let model: TodayModel
  /// Nil until read, or where it could not be.
  let list: SavedMealList?
  /// The earlier day they are added to. Nil for meals eaten now.
  let missedOn: LocalDay?
  /// Why the last one tapped was not added.
  let problem: String?
  let add: @MainActor (SavedMeal) -> Void
  @State private var opened: SavedMeal?

  var body: some View {
    Page {
      if let missedOn {
        CardNotes { Text("For \(missedOn.weekdayAndDate)") }
      }
      if let list {
        if !list.all.isEmpty {
          CardRows {
            ForEach(list.all) { saved in
              SavedMealRow(
                saved: saved, unit: model.unit, open: { opened = saved }, add: { add(saved) })
            }
          }
        } else if list.note == nil {
          Text("No saved meals")
        }
        DayNotes(notes: [list.note].compactMap(\.self))
      }
    }
    // Pinned, so that it is seen wherever the list has been scrolled to.
    .footer(
      "", isShown: false, action: {},
      above: { if let problem { PinnedNote(words: problem) } }
    )
    .navigationTitle("My meals")
    .navigationDestination(item: $opened) { saved in
      SavedMealScreen(model: model, saved: saved)
    }
  }
}

/// One saved meal, to be renamed or removed. Meals logged from it stay as they are.
private struct SavedMealScreen: View {
  let model: TodayModel
  let saved: SavedMeal
  @State private var name: String
  @State private var saving = Saving()
  @State private var problem: String?
  @State private var isAsking = false
  @Environment(AppLockKeeper.self) private var lock
  @Environment(\.dismiss) private var dismiss

  init(model: TodayModel, saved: SavedMeal) {
    self.model = model
    self.saved = saved
    _name = State(initialValue: saved.name)
  }

  var body: some View {
    Page {
      CardRows {
        SavedMealNameRow(name: $name, problem: problem)
      }
      CardRows {
        LinkRow(title: "Remove from my meals") { isAsking = true }
      }
    }
    .footer("Save name") {
      change("That didn't save. Try Save name again.") {
        try await model.rename(saved, to: name)
      }
    }
    .disabled(saving.isRunning)
    .asksBeforeLeaving(name != saved.name, isSaving: saving.isRunning)
    .navigationTitle(saved.name)
    .navigationBarTitleDisplayMode(.inline)
    .themed()
    .alert("Remove from my meals?", isPresented: $isAsking) {
      Button("Remove", role: .destructive) {
        change("That didn't remove. Try Remove from my meals again.") {
          try await model.remove(saved)
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Meals you have logged stay as they are.")
    }
  }

  /// Goes back once `act` is done, and says why where it is not.
  private func change(_ failure: String, _ act: @escaping @MainActor () async throws -> Void) {
    problem = nil
    saving.start {
      do {
        try await act()
        dismiss()
      } catch {
        let words = (error as? SavedMeal.Refusal)?.words(in: model.unit) ?? failure
        problem = words
        announce(words, unlessCoveredBy: lock)
        throw error
      }
    }
  }
}
