import FamilySharing
import Foundation
import ImageIO
import Tracking
import Vision

/// Vision's text recognition, which runs on the phone. The picture is held only while it is read.
struct VisionLabelReader: LabelTextReader {
  private let limit: TimeLimit

  init(limit: Duration = Rules.labelReadingLimit) {
    self.limit = TimeLimit(limit)
  }

  func read(_ picture: Data) async throws -> [LabelPiece] {
    try await limit.run { try await Self.recognise(picture) }
  }

  private static func recognise(_ picture: Data) async throws -> [LabelPiece] {
    // Shared only so that it can be cancelled while it runs.
    nonisolated(unsafe) let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Correction toward words could change a figure.
    request.usesLanguageCorrection = false
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        // Vision holds its thread until it is done, so it is given one of its own.
        DispatchQueue.global(qos: .userInitiated).async {
          continuation.resume(with: Result { try pieces(of: picture, using: request) })
        }
      }
    } onCancel: {
      request.cancel()
    }
  }

  private static func pieces(
    of picture: Data, using request: VNRecognizeTextRequest
  ) throws -> [LabelPiece] {
    guard let source = CGImageSourceCreateWithData(picture as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw UnreadablePicture() }
    let handler = VNImageRequestHandler(cgImage: image, orientation: orientation(of: source))
    try handler.perform([request])
    return (request.results ?? []).compactMap { observation in
      guard let text = observation.topCandidates(1).first?.string else { return nil }
      // Vision measures from the bottom left, of the picture the right way up.
      let box = observation.boundingBox
      return LabelPiece(
        text, left: box.minX, top: 1 - box.maxY, width: box.width, height: box.height)
    }
  }

  /// A camera stores its pixels as the sensor sees them, and says beside them which way is up.
  private static func orientation(of source: CGImageSource) -> CGImagePropertyOrientation {
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    let stated = properties?[kCGImagePropertyOrientation] as? UInt32
    return stated.flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
  }
}
