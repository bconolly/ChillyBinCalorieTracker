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
  /// Long enough that a simulator that has only just started does not run out of it.
  private let reader = VisionLabelReader(limit: .seconds(60))

  @Test func readsADrawnPanel() async throws {
    let picture = try #require(panel(australian).pngData())
    let pieces = try await reader.read(picture)
    try checkReading(pieces)
  }

  /// Stored on its side, as a camera held upright stores it, with a note of which way is up.
  @Test func readsAPhotoStoredOnItsSide() async throws {
    let photo = try Self.jpeg(Self.onItsSide(panel(australian)), orientation: .right)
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

  /// Small print, as on a photo of a whole packet: a line about 1/60 of the height.
  @Test func readsSmallPrint() async throws {
    let small = panel(australian, size: CGSize(width: 1500, height: 2000), fontSize: 28)
    let pieces = try await reader.read(try #require(small.pngData()))
    try checkReading(pieces)
  }

  @Test func neverConfirmsTheWrongColumnWhenColumnsAreClose() async throws {
    let close = panel(australian, gap: 10)
    let reading = LabelReading(try await reader.read(try #require(close.pngData())))
    if let offered = reading.offered, !offered.needsChecking {
      let printed = offered.basis == .serving ? 1050 : 1750
      #expect(offered.energy == Energy(kilojoules: printed))
    }
  }

  /// The heading per 100 g and the figure per serve are lost, and nothing shows the gap.
  @Test func asksForACheckWhereARowOfOneColumnArrivesWhole() async throws {
    let close = panel([["Per serve"], ["Energy", "1750 kJ (418 Cal)"]], gap: 10)
    let reading = LabelReading(try await reader.read(try #require(close.pngData())))
    #expect(reading.offered?.needsChecking != false)
  }

  @Test func decodesALargePhotoNoLargerThanItsLimit() throws {
    let size = CGSize(width: Rules.longestPictureSide + 1000, height: 3000)
    let large = try Self.jpeg(panel([], size: size), orientation: .right)
    let decoded = try UprightPicture.decode(large, longestSide: Rules.longestPictureSide)
    #expect(decoded.height == Rules.longestPictureSide)
    // Turned the right way up.
    #expect(decoded.width < decoded.height)
  }

  /// The quick look finds a panel's words on a smaller copy.
  @Test func readsAPanelQuicklyFromASmallerCopy() async throws {
    let large = panel(australian, size: CGSize(width: 2400, height: 1200), fontSize: 80)
    let picture = try #require(large.pngData())
    let smaller = try VisionLabelReader.decoded(picture, detail: .quick)
    #expect(smaller.width == Rules.quickPictureSide)
    #expect(try VisionLabelReader.decoded(picture, detail: .full).width == 2400)
    let pieces = try await reader.read(picture, detail: .quick)
    #expect(LabelCrop.showsPanel(pieces))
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

  /// Cancelled once the picture is decoded, and held there until it is.
  @Test func stopsBeforeVisionWhenCancelled() async throws {
    let picture = try #require(panel(australian).pngData())
    let (reached, reach) = AsyncStream.makeStream(of: Void.self)
    let resume = DispatchSemaphore(value: 0)
    let call = Task {
      try await VisionLabelReader.recognise(picture) {
        reach.yield()
        resume.wait()
      }
    }
    var signals = reached.makeAsyncIterator()
    _ = await signals.next()
    call.cancel()
    resume.signal()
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

  /// A picture drawn for a test, one pixel to the point, with no transparency.
  nonisolated static func renderer(_ size: CGSize) -> UIGraphicsImageRenderer {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format)
  }

  /// Black on white. The columns are far enough apart to be read as cells, unless each cell is to
  /// follow the one before after `gap`.
  private func panel(
    _ rows: [[String]], size: CGSize = CGSize(width: 1200, height: 600), fontSize: CGFloat = 40,
    gap: CGFloat? = nil
  ) -> UIImage {
    let style: [NSAttributedString.Key: Any] = [
      .font: UIFont.systemFont(ofSize: fontSize), .foregroundColor: UIColor.black,
    ]
    return Self.renderer(size).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      for (row, cells) in rows.enumerated() {
        var next: CGFloat = 40
        for (column, text) in cells.enumerated() where !text.isEmpty {
          let left = gap == nil ? 40 + 400 * CGFloat(column) : next
          let place = CGPoint(x: left, y: 40 + 2 * fontSize * CGFloat(row))
          (text as NSString).draw(at: place, withAttributes: style)
          next = left + (text as NSString).size(withAttributes: style).width + (gap ?? 0)
        }
      }
    }
  }

  /// The pixels turned a quarter anticlockwise.
  nonisolated static func onItsSide(_ image: UIImage) -> UIImage {
    let size = CGSize(width: image.size.height, height: image.size.width)
    return Self.renderer(size).image { context in
      context.cgContext.translateBy(x: 0, y: size.height)
      context.cgContext.rotate(by: -.pi / 2)
      image.draw(at: .zero)
    }
  }

  nonisolated static func jpeg(_ image: UIImage, orientation: CGImagePropertyOrientation) throws
    -> Data
  {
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
