import FamilySharing
import Foundation
import FoundationModels
import Tracking

/// What both uses of Apple's model on this phone share.
enum OnDeviceModel {
  /// One for the app, so that two pictures are never in the model at once. A call that has timed
  /// out keeps it until the model is done.
  static let turn = OneAtATime()

  /// Whether the model is here and ready, takes pictures and writes the English asked of it.
  static func isReady() -> Bool {
    let model = SystemLanguageModel.default
    guard case .available = model.availability else { return false }
    return model.capabilities.contains(.vision)
      && model.supportsLocale(Locale(identifier: "en_AU"))
  }

  /// Gets the model ready ahead of the first picture, where it can be asked, off the main thread
  /// and without taking the turn. Returns when the caller is cancelled, or after a while.
  @concurrent static func stayReady() async {
    guard isReady() else { return }
    let ready = session("")
    ready.prewarm()
    // Held meanwhile, as what was loaded may be let go with the session.
    try? await Task.sleep(for: .seconds(600))
    withExtendedLifetime(ready) {}
  }

  /// A new session for each picture, with no tools, so that nothing carries from one to another.
  static func session(_ instructions: String) -> LanguageModelSession {
    LanguageModelSession(
      model: SystemLanguageModel.default, instructions: Instructions { instructions })
  }

  /// The likeliest answer each time.
  static func options(mostTokens: Int) -> GenerationOptions {
    GenerationOptions(
      samplingMode: .greedy, temperature: nil, maximumResponseTokens: mostTokens)
  }

  /// The app's own word for an error of the model, so that nothing of the error is kept. One it
  /// does not know is given back as it is.
  static func plain(_ error: any Error) -> any Error {
    switch error {
    case let error as LanguageModelError: failure(for: error) ?? error
    case is SystemLanguageModel.Error: ModelFailure.cannotBeAsked
    default: error
    }
  }

  // The errors' payloads have no public initialiser, so no test can build one to check this.
  private static func failure(for error: LanguageModelError) -> ModelFailure? {
    switch error {
    case .guardrailViolation, .refusal: .declined
    case .timeout: .tookTooLong
    // A simulator can give a context of no size, so that any request is too long for it.
    case .contextSizeExceeded, .rateLimited, .unsupportedCapability, .unsupportedTranscriptContent,
      .unsupportedGenerationGuide, .unsupportedLanguageOrLocale:
      .cannotBeAsked
    @unknown default: nil
    }
  }
}

/// How a call to the model is held to one at a time and to its time limit.
struct ModelCall: Sendable {
  private let limit: TimeLimit
  private let turn: OneAtATime
  private let canBeAsked: @Sendable () -> Bool

  init(
    limit: Duration = Rules.photoRecognitionLimit, turn: OneAtATime = OnDeviceModel.turn,
    canBeAsked: @escaping @Sendable () -> Bool = { OnDeviceModel.isReady() }
  ) {
    self.limit = TimeLimit(limit)
    self.turn = turn
    self.canBeAsked = canBeAsked
  }

  /// One call about a picture. The limit counts the wait for the turn. Only cancellation of the
  /// call, a timeout, a picture that cannot be read and a model that cannot be asked are thrown. A
  /// model that will not answer, or any other error, such as an answer it garbled or a
  /// cancellation nobody asked for, gives `nothing`.
  func answer<Answer: Sendable>(
    otherwise nothing: Answer, _ work: @escaping @Sendable () async throws -> Answer
  ) async throws -> Answer {
    try await limit.run { [turn, canBeAsked] in
      try await turn.run {
        guard canBeAsked() else { throw RecogniserUnavailable() }
        do {
          return try await work()
        } catch let failure as ModelFailure {
          return try failure.answer(declined: nothing)
        } catch
          where (error is CancellationError && Task.isCancelled) || error is TimedOut
          || error is UnreadablePicture
        {
          throw error
        } catch {
          return nothing
        }
      }
    }
  }
}
