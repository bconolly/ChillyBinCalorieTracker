import Foundation

@testable import Tracking

/// The files of the checkout that tests read. Only the Domain's tests may: the app's run inside
/// the app, where macOS can hold a read of the checkout until someone answers a privacy prompt.
let repository = URL(filePath: #filePath).deletingLastPathComponent()
  .appending(path: "../../..").standardized

let mockups = repository.appending(path: "docs/plan/mockups/sprig")

/// Where the drawings put the garden's things, as they were drawn.
struct DrawnPlaces: Decodable {
  /// The count's place has no name.
  struct Place: Decodable {
    let name: String?
    let x, y, size: Double
    var box: DrawnBox { DrawnBox(x: x, y: y, width: size, height: size) }
  }
  let viewBox: [Double]
  let items: [Place]
  let more: Place

  static func read() throws -> DrawnPlaces {
    let file = mockups.appending(path: "places.json")
    return try JSONDecoder().decode(DrawnPlaces.self, from: Data(contentsOf: file))
  }
}
