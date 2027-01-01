import FamilySharing
import Foundation
import ImageIO
import Tracking
import Vision
import os

/// Vision's text recognition, which runs on the phone. The picture is held only while it is read.
struct VisionLabelReader: LabelTextReader {
  /// One for the app, so that two pictures are never in Vision at once. A read that has timed
  /// out keeps it until Vision is done.
  private static let turn = OneAtATime()
  private let limit: TimeLimit

  init(limit: Duration = Rules.labelReadingLimit) {
    self.limit = TimeLimit(limit)
  }

  func read(_ picture: Data, detail: LabelTextDetail) async throws -> [LabelPiece] {
    try await limit.run {
      try await Self.turn.run { try await Self.recognise(picture, detail: detail) }
    }
  }

  /// The picture the way up it was taken, no larger than `detail` looks at.
  static func decoded(_ picture: Data, detail: LabelTextDetail) throws -> CGImage {
    try UprightPicture.decode(picture, longestSide: detail.longestSide)
  }

  /// `beforeVision` is called once the picture is decoded, so that a test can cancel there.
  static func recognise(
    _ picture: Data, detail: LabelTextDetail = .full,
    beforeVision: @escaping @Sendable () -> Void = {}
  ) async throws -> [LabelPiece] {
    // Shared only so that it can be cancelled while it runs.
    nonisolated(unsafe) let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Correction toward words could change a figure.
    request.usesLanguageCorrection = false
    // Vision's own floor of 1/32 would skip the print of a packet photographed whole.
    request.minimumTextHeight = Rules.smallestLabelText
    // Cancelling the request may do nothing before Vision has it, so this is looked at between
    // the steps.
    let isCancelled = OSAllocatedUnfairLock(initialState: false)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        // Vision holds its thread until it is done, so it is given one of its own.
        DispatchQueue.global(qos: .userInitiated).async {
          continuation.resume(
            with: Result {
              func stopIfCancelled() throws {
                if isCancelled.withLock({ $0 }) { throw CancellationError() }
              }
              try stopIfCancelled()
              let image = try decoded(picture, detail: detail)
              beforeVision()
              try stopIfCancelled()
              return try pieces(of: image, using: request)
            })
        }
      }
    } onCancel: {
      isCancelled.withLock { $0 = true }
      request.cancel()
    }
  }

  private static func pieces(
    of image: CGImage, using request: VNRecognizeTextRequest
  ) throws -> [LabelPiece] {
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { observation in
      guard let text = observation.topCandidates(1).first?.string else { return nil }
      // Vision measures from the bottom left.
      let box = observation.boundingBox
      return LabelPiece(
        text, left: box.minX, top: 1 - box.maxY, width: box.width, height: box.height)
    }
  }
}
