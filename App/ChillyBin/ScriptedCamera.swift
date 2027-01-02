#if DEBUG
  import Tracking
  import UIKit

  /// Stands in for the camera in tests of the screens. Its photos are of made-up labels or a
  /// made-up plate drawn here, or of nothing.
  actor ScriptedCamera: PhotoSource {
    enum Script: String, CaseIterable {
      case refused
      /// One empty photo, and a second one asked for ends the app, so that a test sees it.
      case photo
      /// A label with two columns that agree.
      case label
      /// A label panel whose one figure the reader is not sure of, and whose figure the model reads
      /// otherwise.
      case unsure
      /// A label panel with no energy figure, which the model cannot be asked about.
      case noFigure
      /// A label with one figure and nothing to check it against.
      case doubtful
      /// A picture with no words.
      case blank
      /// A plate with four foods, all in the food list.
      case meal
      /// A plate with a food that is not in the list.
      case unknown
      /// A plate that nothing is found on.
      case noFood
      /// A plate that is still being checked when a test is done.
      case checking
      /// A plate with one food named only by its kind, which the model is asked about again.
      case vague
      /// A shot that is captured and whose file is never made.
      case finishing
      /// A shot that is never captured.
      case holdStill

      /// Whether its picture is the plate, which has no words.
      var isPlate: Bool {
        switch self {
        case .meal, .unknown, .noFood, .checking, .vague: true
        case .refused, .photo, .label, .unsure, .noFigure, .doubtful, .blank, .finishing,
          .holdStill:
          false
        }
      }
    }

    private let script: Script
    private var isTaken = false

    init(_ script: Script) {
      self.script = script
    }

    nonisolated func states() -> AsyncStream<CameraState> {
      AsyncStream { $0.yield(script == .refused ? .refused : .ready) }
    }

    func photo(captured: @escaping @Sendable () -> Void) async throws -> Data {
      if script != .holdStill { captured() }
      // Longer than the keeper waits for any photo.
      if script == .finishing || script == .holdStill { try await Task.sleep(for: .seconds(600)) }
      precondition(script != .photo || !isTaken, "a second photo was asked for")
      isTaken = true
      return switch script {
      case .refused, .photo, .finishing, .holdStill: Data()
      case .label:
        Self.drawn([
          ["NUTRITION INFORMATION"], ["Serving size: 60 g"],
          ["", "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
          ["Protein", "6.0 g", "10.0 g"], ["Sodium", "90 mg", "150 mg"],
        ])
      case .unsure:
        Self.drawn([
          ["NUTRITION INFORMATION"], ["Serving size: 60 g"], ["", "Per serve"],
          ["Energy", "1050 kJ"], ["Protein", "6.0 g"],
        ])
      case .noFigure:
        Self.drawn([
          ["NUTRITION INFORMATION"], ["Serving size: 60 g"], ["Energy"], ["Protein", "6.0 g"],
          ["Sodium", "90 mg"],
        ])
      case .doubtful: Self.drawn([["", "Per serve"], ["Energy", "1050 kJ"]])
      case .blank: Self.drawn([])
      case .meal, .unknown, .noFood, .checking, .vague: Self.plate()
      }
    }

    private static func plate() -> Data {
      image(CGSize(width: 1200, height: 900)) { context in
        UIColor.brown.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        UIColor.white.setFill()
        context.cgContext.fillEllipse(in: CGRect(x: 250, y: 100, width: 700, height: 700))
        let foods: [(UIColor, CGRect)] = [
          (.orange, CGRect(x: 600, y: 270, width: 230, height: 180)),
          (.lightGray, CGRect(x: 380, y: 290, width: 190, height: 190)),
          (.green, CGRect(x: 520, y: 520, width: 260, height: 140)),
        ]
        for (colour, place) in foods {
          colour.setFill()
          context.cgContext.fillEllipse(in: place)
        }
      }
    }

    private static func image(
      _ size: CGSize, draw: (UIGraphicsImageRendererContext) -> Void
    ) -> Data {
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      return UIGraphicsImageRenderer(size: size, format: format).pngData(actions: draw)
    }

    /// Black on white, with the columns far enough apart to be read as cells.
    private static func drawn(_ rows: [[String]]) -> Data {
      let size = CGSize(width: 1200, height: 600)
      let style: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.black,
      ]
      return image(size) { context in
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
  }

  /// Stands in for the model in the same tests, with what it would say of the plate.
  struct ScriptedRecogniser: FoodRecogniser {
    let script: ScriptedCamera.Script

    func foods(in picture: Data) async throws -> [SeenFood] {
      let meal = ["chicken", "rice", "broccoli"].map { SeenFood(name: $0, count: 1) }
      switch script {
      case .meal: return meal + [SeenFood(name: "dressing", count: 1)]
      case .unknown: return meal + [SeenFood(name: "House sauce", count: 1)]
      case .vague: return [SeenFood(name: "cake", count: 1)]
      case .checking:
        // Longer than any test waits, and ended when the screen is left.
        try await Task.sleep(for: .seconds(600))
        return []
      case .refused, .photo, .label, .unsure, .noFigure, .doubtful, .blank, .noFood, .finishing,
        .holdStill:
        return []
      }
    }
  }

  /// Stands in for the model that chooses between foods. It chooses only for the vague plate, so
  /// that the "chicken" of the other plates stays as it was seen.
  struct ScriptedChooser: FoodChooser {
    let script: ScriptedCamera.Script

    func likeliest(of choices: [String], for name: String, in picture: Data) async throws
      -> [String]
    {
      script == .vague ? ["cheesecake", "quiche", "custard tart"] : []
    }
  }

  /// Stands in for the model that reads a label. It can be asked only where the script has an
  /// answer for it.
  struct ScriptedAsker: LabelAsker {
    let script: ScriptedCamera.Script

    func answer(for picture: Data, within crop: LabelCrop) async throws -> LabelAnswer {
      guard script == .unsure else { throw RecogniserUnavailable() }
      return LabelAnswer(
        showsEnergy: true, firstColumn: "Per serve", secondColumn: "none", servingSize: "60 g",
        energyPerServing: "1180 kJ", energyPer100: "none")
    }
  }

  /// Stands in for the reader on the plate. A simulator just started is slow to find that it has
  /// no words, which would hold up every test of a meal.
  struct WordlessReader: LabelTextReader {
    func read(_ picture: Data, detail: LabelTextDetail) async throws -> [LabelPiece] { [] }
  }
#endif
