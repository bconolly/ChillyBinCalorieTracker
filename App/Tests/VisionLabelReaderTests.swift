import FamilySharing
import Foundation
import ImageIO
import Testing
import Tracking
import UIKit
import UniformTypeIdentifiers

@testable import ChillyBin

/// A nutrition panel, a row at a time and a cell for each column.
private let australian = [
  ["NUTRITION INFORMATION"], ["Serving size: 60 g"],
  ["", "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
  ["Protein", "6.0 g", "10.0 g"], ["Sodium", "90 mg", "150 mg"],
]

@MainActor @Suite struct VisionLabelReaderTests {
  private let reader = VisionLabelReader()

  @Test func readsADrawnPanel() async throws {
    let picture = try #require(panel(australian).pngData())
    let pieces = try await reader.read(picture)
    try checkReading(pieces)
  }

  /// Stored on its side, as a camera held upright stores it, with a note of which way is up.
  @Test func readsAPhotoStoredOnItsSide() async throws {
    let photo = try jpeg(onItsSide(panel(australian)), orientation: .right)
    let pieces = try await reader.read(photo)
    try checkReading(pieces)
  }

  @Test func readsAUKPanel() async throws {
    let uk = panel([
      ["Typical values", "per 100g", "per serving (30g)"], ["Energy", "1550kJ", "465kJ"],
      ["", "370kcal", "111kcal"],
    ])
    let reading = LabelReading(try await reader.read(try #require(uk.pngData())))
    #expect(reading.per100 == Energy(kilojoules: 1550))
    #expect(reading.perServing == Energy(kilojoules: 465))
  }

  @Test func findsNoTextInABlankPicture() async throws {
    let blank = try #require(panel([]).pngData())
    #expect(try await reader.read(blank).isEmpty)
  }

  @Test(arguments: [Data(), Data("not a picture".utf8)])
  func refusesWhatIsNotAPicture(data: Data) async {
    await #expect(throws: UnreadablePicture.self) { try await reader.read(data) }
  }

  @Test func givesUpAtItsTimeLimit() async throws {
    let picture = try #require(panel(australian).pngData())
    let hurried = VisionLabelReader(limit: .zero)
    await #expect(throws: TimedOut.self) { try await hurried.read(picture) }
  }

  @Test func stopsWhenCancelled() async throws {
    let picture = try #require(panel(australian).pngData())
    let call = Task { try await reader.read(picture) }
    call.cancel()
    await #expect(throws: CancellationError.self) { try await call.value }
  }

  private func checkReading(_ pieces: [LabelPiece]) throws {
    let reading = LabelReading(pieces)
    #expect(reading.servingSize == LabelAmount(tenths: 600, unit: .grams))
    #expect(reading.perServing == Energy(kilojoules: 1050))
    #expect(reading.per100 == Energy(kilojoules: 1750))
    #expect(reading.offered?.needsChecking == false)
    // Measured from the top: the title is above the foot of the panel.
    let title = try #require(pieces.first { $0.text.contains("NUTRITION") })
    let foot = try #require(pieces.first { $0.text.contains("Sodium") })
    #expect(title.top < foot.top)
    #expect(pieces.allSatisfy { $0.left >= 0 && $0.top >= 0 && $0.width <= 1 && $0.height <= 1 })
  }

  private func renderer(_ size: CGSize) -> UIGraphicsImageRenderer {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format)
  }

  /// Black on white, in columns far enough apart to be read as cells.
  private func panel(_ rows: [[String]]) -> UIImage {
    let size = CGSize(width: 1200, height: 600)
    let style: [NSAttributedString.Key: Any] = [
      .font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.black,
    ]
    return renderer(size).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      for (row, cells) in rows.enumerated() {
        for (column, text) in cells.enumerated() {
          let place = CGPoint(x: 40 + 400 * column, y: 40 + 80 * row)
          (text as NSString).draw(at: place, withAttributes: style)
        }
      }
    }
  }

  /// The pixels turned a quarter anticlockwise.
  private func onItsSide(_ image: UIImage) -> UIImage {
    let size = CGSize(width: image.size.height, height: image.size.width)
    return renderer(size).image { context in
      context.cgContext.translateBy(x: 0, y: size.height)
      context.cgContext.rotate(by: -.pi / 2)
      image.draw(at: .zero)
    }
  }

  private func jpeg(_ image: UIImage, orientation: CGImagePropertyOrientation) throws -> Data {
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(
        data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil))
    let properties = [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary
    CGImageDestinationAddImage(destination, try #require(image.cgImage), properties)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
  }
}
