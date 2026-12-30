import SwiftUI
import Testing
import Tracking
import UIKit

@testable import ChillyBin

private let repository = URL(filePath: #filePath).deletingLastPathComponent()
  .appending(path: "../..").standardized
private let mockups = repository.appending(path: "docs/plan/mockups/sprig")

@MainActor @Suite struct SprigViewTests {
  @Test(arguments: Growth.Stage.allCases)
  func everyStageHasADrawing(stage: Growth.Stage) throws {
    let drawing = try #require(UIImage(named: SprigArt.drawing(of: stage)))
    #expect(drawing.size == SprigArt.box.size)
  }

  @Test func everyGardenPlaceHasADrawingOfItsSize() throws {
    #expect(SprigArt.places.count == Rules.gardenPlaces)
    for (index, place) in SprigArt.places.enumerated() {
      let drawing = try #require(UIImage(named: SprigArt.item(at: index)), "item \(index + 1)")
      #expect(drawing.size == place.size, "item \(index + 1)")
    }
  }

  @Test func theItemsAreWhereTheDrawingsPutThem() throws {
    struct Place: Decodable {
      let x, y, size: Double
      var rect: CGRect { CGRect(x: x, y: y, width: size, height: size) }
    }
    struct Drawn: Decodable {
      let viewBox: [Double]
      let items: [Place]
      let more: Place
    }
    let file = mockups.appending(path: "places.json")
    let drawn = try JSONDecoder().decode(Drawn.self, from: Data(contentsOf: file))
    let box = SprigArt.box
    let viewBox = [box.minX, box.minY, box.width, box.height].map { Double($0) }
    #expect(drawn.viewBox == viewBox)
    #expect(drawn.items.map(\.rect) == SprigArt.places)
    #expect(drawn.more.rect == SprigArt.morePlace)
  }

  /// The catalog holds copies, so that a drawing changed in one place alone is noticed.
  @Test func theCatalogHoldsTheDrawingsAsTheyWereDrawn() throws {
    let names = try FileManager.default.contentsOfDirectory(
      atPath: mockups.path(percentEncoded: false)
    )
    .filter { $0.hasSuffix(".svg") }
    #expect(names.count == Growth.Stage.allCases.count + Rules.gardenPlaces)
    let catalog = repository.appending(path: "App/ChillyBin/Assets.xcassets/Sprig")
    for name in names {
      let set = name.replacing(".svg", with: ".imageset")
      let copy = try Data(contentsOf: catalog.appending(path: "\(set)/\(name)"))
      #expect(try copy == Data(contentsOf: mockups.appending(path: name)), "\(name)")
    }
  }

  /// The pictures are also saved for a person to look at.
  @Test(arguments: [0, 4, 18, 38, 64, 100, 136, 154, 1_000_000])
  func drawsSprig(points: Int) throws {
    let picture = try render(points)
    let data = try #require(UIImage(cgImage: picture).pngData())
    if let folder = ProcessInfo.processInfo.environment["PROOF_DIR"] {
      try data.write(to: URL(filePath: folder).appending(path: "sprig-\(points).png"))
    }
  }

  /// A point of the body, between the eyes and the leaves, is green.
  @Test(arguments: [0, 64])
  func drawsSprigsBodyAboveTheGround(points: Int) throws {
    let body = try pixel(at: CGPoint(x: 0, y: -60), points: points)
    let green = [0x8F, 0xD2, 0x67, 0xFF]
    #expect(zip(body, green).allSatisfy { abs($0 - $1) <= 8 }, "\(body)")
  }

  @Test func leavesTheSkyClear() throws {
    #expect(try pixel(at: CGPoint(x: -135, y: -187), points: 0)[3] == 0)
  }

  /// A petal of the first item, the orange flower, in a place nothing else is drawn.
  @Test func drawsTheFirstItemInItsPlace() throws {
    let petal = CGPoint(x: -119, y: -28)
    // The garden starts at 64 points and gains an item every 6.
    let (none, oneItem) = (64, 70)
    #expect(try pixel(at: petal, points: none)[3] == 0)
    let drawn = try pixel(at: petal, points: oneItem)
    #expect(drawn[0] > 200 && drawn[2] < 100 && drawn[3] == 255, "\(drawn)")
  }

  /// One pixel for each unit of the drawings.
  private func render(_ points: Int) throws -> CGImage {
    let growth = try #require(Growth(points: points))
    let size = SprigArt.box.size
    let view = SprigView(growth: growth).frame(width: size.width, height: size.height)
    return try #require(ImageRenderer(content: view).cgImage)
  }

  /// Red, green, blue and alpha where a point of the drawings lands, the picture's size allowed
  /// for.
  private func pixel(at point: CGPoint, points: Int) throws -> [Int] {
    let scale = try #require(Growth(points: points)).drawingScale
    let x = point.x * scale - SprigArt.box.minX
    let y = point.y * scale - SprigArt.box.minY
    let one = try #require(try render(points).cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    try bytes.withUnsafeMutableBytes { buffer in
      let context = try #require(
        CGContext(
          data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return bytes.map(Int.init)
  }
}
