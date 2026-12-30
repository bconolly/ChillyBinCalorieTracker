import Foundation
import Testing

@testable import Tracking

struct DrawingsTests {
  @Test func theItemsAreWhereTheDrawingsPutThem() throws {
    let drawn = try DrawnPlaces.read()
    let box = SprigLayout.box
    #expect(drawn.viewBox == [box.x, box.y, box.width, box.height])
    #expect(SprigLayout.places.count == Rules.gardenPlaces)
    #expect(drawn.items.map(\.box) == SprigLayout.places)
    #expect(drawn.more.box == SprigLayout.morePlace)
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

  /// Covers everything built into the app's tests. The UI tests are left out, as their runner is an
  /// app of its own, from which saving proof into the checkout works.
  @Test func theAppsOwnTestsDoNotReachIntoTheCheckout() throws {
    for folder in ["App/Tests", "Domain/Sources/TestSupport"] {
      let root = repository.appending(path: folder)
      let files = try FileManager.default.subpathsOfDirectory(
        atPath: root.path(percentEncoded: false)
      )
      .filter { $0.hasSuffix(".swift") && !$0.hasPrefix("UI/") }
      #expect(!files.isEmpty, "\(folder)")
      for file in files {
        let source = try String(contentsOf: root.appending(path: file), encoding: .utf8)
        for reach in ["#filePath", "PROOF_DIR"] {
          #expect(!source.contains(reach), "\(folder)/\(file) mentions \(reach)")
        }
      }
    }
  }
}
