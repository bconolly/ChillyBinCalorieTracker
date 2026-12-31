import AVFoundation
import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// Where the capture screen gets its photo from.
  @Entry var photoSource: any PhotoSource = CameraPhotoSource()
}

/// Takes a photo of a packet's label and shows what it reads, or goes on to typing the food.
struct CaptureScreen: View {
  let taker: FoodTaker
  let typeIt: @MainActor () -> Void
  @State private var keeper: CaptureKeeper
  @State private var label: LabelKeeper
  private let source: any PhotoSource
  /// The lock can cover the app once it is in front again, and then the camera stays off.
  @Environment(AppLockKeeper.self) private var lock
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.openURL) private var openURL

  init(
    source: any PhotoSource, reader: any LabelTextReader, taker: FoodTaker,
    typeIt: @escaping @MainActor () -> Void
  ) {
    self.source = source
    self.taker = taker
    self.typeIt = typeIt
    _keeper = State(initialValue: CaptureKeeper(source: source))
    _label = State(initialValue: LabelKeeper(reader: reader))
  }

  private var isCameraOn: Bool {
    scenePhase == .active && !lock.lock.isCovered && keeper.needsCamera
  }

  var body: some View {
    // Not a `Group`, which would start the task again with each thing shown.
    ZStack {
      if case .taken(let picture) = keeper.phase {
        LabelResultScreen(
          taker: taker, label: label, picture: picture, used: keeper.dropPicture,
          retake: retake, typeIt: typeInstead)
      } else {
        camera
      }
    }
    .themed()
    .navigationTitle(label.proposal == nil ? "Scan a label" : "Check the label")
    .navigationBarTitleDisplayMode(.inline)
    .task(id: isCameraOn) { if isCameraOn { await keeper.watch() } }
    .onChange(of: keeper.phase) { old, new in say(new, after: old) }
    .onChange(of: keeper.failed) { _, failed in
      if failed { announce(Self.failedWords) }
    }
  }

  private var camera: some View {
    VStack(spacing: 8) {
      // Gives way to large text, so that the buttons stay.
      finder
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(.rect(cornerRadius: Theme.corner))
      if keeper.failed {
        PinnedNote(words: Self.failedWords)
      }
      mainButton
      SecondButton(title: "Type it in", action: typeInstead)
        .accessibilityIdentifier("captureTypeIt")
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  private func retake() {
    label.draft.retake()
    keeper.retake()
  }

  private func typeInstead() {
    label.draft.discard()
    typeIt()
  }

  private var mainButton: some View {
    Group {
      if keeper.phase == .refused {
        Button("Open Settings") {
          if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
        }
      } else {
        Button("Take photo") { Task { await keeper.take() } }
          .disabled(keeper.phase != .ready)
      }
    }
    .buttonStyle(PrimaryButtonStyle())
  }

  @ViewBuilder private var finder: some View {
    switch keeper.phase {
    case .ready, .taking:
      preview
        .overlay { CornerMarks().padding(16) }
        .accessibilityElement()
        .accessibilityLabel("Camera view of the label")
    case .starting:
      Notice(words: "Getting the camera ready")
    case .refused:
      Notice(words: Self.refusedWords)
    case .unavailable:
      Notice(words: Self.unavailableWords)
    case .taken:
      EmptyView()
    }
  }

  @ViewBuilder private var preview: some View {
    if let camera = source as? CameraPhotoSource {
      CameraPreview(session: camera.session)
    } else {
      // A source with nothing to show, such as the one the tests use.
      Theme.line.color
    }
  }

  private static let refusedWords =
    "ChillyBin isn't allowed to use the camera. You can change that in Settings, or type the food in."
  private static let unavailableWords =
    "The camera can't be used just now. Another app may have it."
  private static let failedWords = "That didn't work. Try again."

  private func say(_ phase: CaptureKeeper.Phase, after old: CaptureKeeper.Phase) {
    switch phase {
    case .refused: announce(Self.refusedWords)
    case .unavailable: announce(Self.unavailableWords)
    // Not again when the picture's bytes are dropped.
    case .taken:
      if case .taken = old {} else { announce(LabelResultScreen.readingWords) }
    case .starting, .ready, .taking: break
    }
  }
}

/// The four corners to line the label up in, as in the mockup.
private struct CornerMarks: View {
  var body: some View {
    GeometryReader { space in
      let (width, height) = (space.size.width, space.size.height)
      let arm = min(40, width / 4, height / 4)
      Path { path in
        for (x, across) in [(0, arm), (width, -arm)] {
          for (y, down) in [(0, arm), (height, -arm)] {
            path.move(to: CGPoint(x: x + across, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + down))
          }
        }
      }
      .stroke(Theme.card.color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
    .accessibilityHidden(true)
  }
}

private struct CameraPreview: UIViewRepresentable {
  let session: AVCaptureSession

  func makeUIView(context: Context) -> PreviewView {
    let view = PreviewView()
    view.layerOfCamera?.session = session
    view.layerOfCamera?.videoGravity = .resizeAspectFill
    return view
  }

  func updateUIView(_ view: PreviewView, context: Context) {}
}

private final class PreviewView: UIView {
  override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

  var layerOfCamera: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }

  override func layoutSubviews() {
    super.layoutSubviews()
    // The app is portrait only.
    if let connection = layerOfCamera?.connection, connection.isVideoRotationAngleSupported(90) {
      connection.videoRotationAngle = 90
    }
  }
}
