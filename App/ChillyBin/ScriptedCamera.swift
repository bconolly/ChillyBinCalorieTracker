#if DEBUG
  import Tracking
  import UIKit

  /// Stands in for the camera in tests of the screens. Its photos are of made-up labels drawn
  /// here, or of nothing.
  actor ScriptedCamera: PhotoSource {
    enum Script: String, CaseIterable {
      case refused
      /// One empty photo, and a second one asked for ends the app, so that a test sees it.
      case photo
      /// A label with two columns that agree.
      case label
      /// A label with one figure and nothing to check it against.
      case doubtful
      /// A picture with no words.
      case blank
    }

    private let script: Script
    private var isTaken = false

    init(_ script: Script) {
      self.script = script
    }

    nonisolated func states() -> AsyncStream<CameraState> {
      AsyncStream { $0.yield(script == .refused ? .refused : .ready) }
    }

    func photo() -> Data {
      precondition(script != .photo || !isTaken, "a second photo was asked for")
      isTaken = true
      return switch script {
      case .refused, .photo: Data()
      case .label:
        Self.drawn([
          ["NUTRITION INFORMATION"], ["Serving size: 60 g"],
          ["", "Per serve", "Per 100 g"], ["Energy", "1050 kJ", "1750 kJ"],
          ["Protein", "6.0 g", "10.0 g"], ["Sodium", "90 mg", "150 mg"],
        ])
      case .doubtful: Self.drawn([["", "Per serve"], ["Energy", "1050 kJ"]])
      case .blank: Self.drawn([])
      }
    }

    /// Black on white, with the columns far enough apart to be read as cells.
    private static func drawn(_ rows: [[String]]) -> Data {
      let size = CGSize(width: 1200, height: 600)
      let style: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: 40), .foregroundColor: UIColor.black,
      ]
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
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
#endif
