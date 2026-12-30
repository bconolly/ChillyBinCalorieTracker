import SwiftUI
import Testing
import Tracking
import UIKit

@testable import ChillyBin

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
    let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..")
    let file = root.appending(path: "docs/plan/mockups/sprig/places.json").standardized
    let drawn = try JSONDecoder().decode(Drawn.self, from: Data(contentsOf: file))
    let box = SprigArt.box
    let viewBox = [box.minX, box.minY, box.width, box.height].map { Double($0) }
    #expect(drawn.viewBox == viewBox)
    #expect(drawn.items.map(\.rect) == SprigArt.places)
    #expect(drawn.more.rect == SprigArt.morePlace)
  }

  /// For a person to look at: the drawings are only proven right by eye.
  @Test(arguments: [0, 4, 18, 38, 64, 100, 136, 154])
  func drawsSprig(points: Int) throws {
    let growth = try #require(Growth(points: points))
    let renderer = ImageRenderer(content: SprigView(growth: growth).frame(width: 280, height: 220))
    renderer.scale = 2
    let picture = try #require(renderer.uiImage?.pngData())
    if let folder = ProcessInfo.processInfo.environment["PROOF_DIR"] {
      try picture.write(to: URL(filePath: folder).appending(path: "sprig-\(points).png"))
    }
  }
}
