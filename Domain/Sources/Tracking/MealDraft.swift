import FamilySharing
import Foundation

/// The food read from a label, as it stands on screen before it is added to a meal.
public struct LabelProposal: Equatable, Sendable {
  /// Why it cannot be added to a meal yet.
  public enum Problem: Error, Equatable {
    /// The read number is more than any food or meal has.
    case tooHigh
    /// The read number has to be confirmed or corrected.
    case needsChecking
    case food(MealFood.Refusal)
  }

  /// Why a typed number was not taken.
  public enum CorrectionRefusal: Error, Equatable, Sendable {
    case figure(TypedMeal.EnergyProblem)
    case tooHigh
  }

  /// What a food is called when it is left unnamed.
  public static let unnamed = "Packaged food"

  /// Whether `read` is for a serve, or for 100 g or mL where the label gives only that.
  public let basis: LabelReading.Basis
  /// What one serving of this proposal weighs. Nil for a serve of a size not read.
  public let servingSize: LabelAmount?
  public fileprivate(set) var read: Energy
  public fileprivate(set) var needsChecking: Bool
  /// Whether `read` is a number the person typed, and so no longer the one read from the label.
  public fileprivate(set) var isCorrected = false
  public fileprivate(set) var name = ""
  /// Servings in halves, so that the arithmetic stays whole.
  fileprivate var halves = 2

  fileprivate init(_ offered: LabelReading.Offered, from reading: LabelReading) {
    basis = offered.basis
    servingSize =
      offered.basis == .serving
      ? reading.servingSize : LabelAmount(tenths: 1000, unit: reading.per100Unit ?? .grams)
    read = offered.energy
    needsChecking = offered.needsChecking
  }

  private var servingsTenths: Int { halves * 5 }
  public var servingsText: String { servingsTenths.tenthsText }
  public var canLower: Bool { halves > Rules.servingHalves.lowerBound }
  public var canRaise: Bool { halves < Rules.servingHalves.upperBound }

  /// Servings times the read number, rounded once, halves up.
  public var total: Energy {
    Energy(kilojoules: (read.kilojoules * halves + 1) / 2)!
  }

  public var problem: Problem? {
    do {
      _ = try food()
      return nil
    } catch {
      return error
    }
  }

  /// The most the read number can be.
  public var limit: Energy {
    basis == .per100 ? Rules.mostEnergyPer100g : .mostPerMeal
  }

  fileprivate mutating func correct(
    _ typed: String, in unit: EnergyUnit
  ) throws(CorrectionRefusal) {
    let figure: Energy
    do {
      figure = try TypedMeal.read(typed, in: unit)
    } catch {
      throw .figure(error)
    }
    let kept = figure.keeping(read, shownIn: unit)
    guard kept <= limit else { throw .tooHigh }
    // The same figure typed again leaves it the one that was read.
    if kept != read { isCorrected = true }
    read = kept
    needsChecking = false
  }

  fileprivate func food() throws(Problem) -> MealFood {
    guard read <= limit else { throw .tooHigh }
    guard !needsChecking else { throw .needsChecking }
    do {
      return try MealFood(
        name: Meal.isBlank(name) ? Self.unnamed : name,
        amount: (servingSize?.text ?? "1 serve").times(tenths: servingsTenths), energy: total)
    } catch {
      throw .food(error)
    }
  }
}

extension LabelAmount {
  /// For example "60 g" or "250 mL".
  public var text: String {
    switch unit {
    case .grams: tenths.tenthGramsText
    case .millilitres: "\(tenths.tenthsText) mL"
    }
  }
}

/// A food being got from a picture. It ends by giving one food to the meal being built, or by
/// being discarded. Only the moves listed for each state do anything.
public struct MealDraft: Sendable {
  /// One go at reading a picture, so that an answer that comes late is known for what it is.
  public struct Attempt: Hashable, Sendable {
    private let id = UUID()
  }

  /// Why there is no food to give.
  public enum Refusal: Error, Equatable {
    case notProposed
    case problem(LabelProposal.Problem)
  }

  /// Why there is nothing to propose.
  public enum Reason: Equatable, Sendable {
    case noEnergyFound, unreadablePicture, tookTooLong
  }

  public enum State: Equatable, Sendable {
    case analysing
    case proposed(LabelProposal)
    case unavailable(Reason)
    case discarded
    /// The food is in the meal.
    case given
  }

  public private(set) var state = State.analysing
  public private(set) var attempt = Attempt()

  public init() {}

  public mutating func found(_ reading: LabelReading, for attempt: Attempt) {
    guard isAwaiting(attempt) else { return }
    guard let offered = reading.offered else {
      state = .unavailable(.noEnergyFound)
      return
    }
    state = .proposed(LabelProposal(offered, from: reading))
  }

  /// The read ended with an error, as a `LabelTextReader` throws. A cancelled one says nothing of
  /// the picture, so the draft stays as it is for the read to be started again.
  public mutating func failed(_ error: any Error, for attempt: Attempt) {
    guard isAwaiting(attempt), !(error is CancellationError) else { return }
    state = .unavailable(error is TimedOut ? .tookTooLong : .unreadablePicture)
  }

  public mutating func retake() {
    guard case .unavailable = state else { return }
    attempt = Attempt()
    state = .analysing
  }

  /// Cancelled, or left to type the food instead.
  public mutating func discard() {
    guard state != .given else { return }
    state = .discarded
  }

  /// The person has looked at the read number and it is right.
  public mutating func confirm() {
    change { $0.needsChecking = false }
  }

  /// Half a serving up or down for each step, held within the limits.
  public mutating func step(_ steps: Int) {
    let most = Rules.servingHalves.upperBound
    // Held first, so that no count of steps overflows.
    let steps = min(max(steps, -most), most)
    change {
      $0.halves = min(max($0.halves + steps, Rules.servingHalves.lowerBound), most)
    }
  }

  /// The number as the person typed it from the label. A refused one changes nothing.
  public mutating func correct(
    _ typed: String, in unit: EnergyUnit
  ) throws(LabelProposal.CorrectionRefusal) {
    guard case .proposed(var proposal) = state else { return }
    try proposal.correct(typed, in: unit)
    state = .proposed(proposal)
  }

  public mutating func rename(_ name: String) {
    change { $0.name = name }
  }

  /// The food as it would be added to the meal. Reading it changes nothing, so that a save that
  /// fails can be tried again.
  public func food() throws(Refusal) -> MealFood {
    guard case .proposed(let proposal) = state else { throw .notProposed }
    do {
      return try proposal.food()
    } catch {
      throw .problem(error)
    }
  }

  /// To be called once the food is saved or listed. Does nothing while there is no food to give.
  public mutating func finish() {
    guard (try? food()) != nil else { return }
    state = .given
  }

  /// Whether an answer for `attempt` is still wanted.
  func isAwaiting(_ attempt: Attempt) -> Bool {
    state == .analysing && attempt == self.attempt
  }

  private mutating func change(_ edit: (inout LabelProposal) -> Void) {
    guard case .proposed(var proposal) = state else { return }
    edit(&proposal)
    state = .proposed(proposal)
  }
}
