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

  func read(_ picture: Data) async throws -> [LabelPiece] {
    try await limit.run { try await Self.turn.run { try await Self.recognise(picture) } }
  }

  /// `beforeVision` is called once the picture is decoded, so that a test can cancel there.
  static func recognise(
    _ picture: Data, beforeVision: @escaping @Sendable () -> Void = {}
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
              let image = try Self.picture(from: picture)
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

  /// The picture the right way up, no larger than the limit. A camera stores its pixels as the
  /// sensor sees them, and says beside them which way is up.
  static func picture(
    from data: Data, longestSide: Int = Rules.longestPictureSide
  ) throws -> CGImage {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: longestSide,
    ]
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw UnreadablePicture() }
    return image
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
