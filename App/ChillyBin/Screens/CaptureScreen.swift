import AVFoundation
import SwiftUI
import Tracking
import UIKit

extension EnvironmentValues {
  /// Where the capture screen gets its photo from.
  @Entry var photoSource: any PhotoSource = CameraPhotoSource()
}

/// What the camera is taking a photo of.
enum CaptureSubject: CaseIterable {
  case food, label

  var name: String {
    switch self {
    case .food: "Food"
    case .label: "Label"
    }
  }

  fileprivate var finderWords: String {
    switch self {
    case .food: "Camera view of your meal"
    case .label: "Camera view of the label"
    }
  }
}

/// Takes a photo of a meal or of a packet's label and shows what is got from it, or goes on to
/// typing the food.
struct CaptureScreen: View {
  let taker: FoodTaker
  let typeIt: @MainActor () -> Void
  @State private var keeper: CaptureKeeper
  @State private var label: LabelKeeper
  @State private var photo: PhotoKeeper
  /// Kept while the screen is, so that another photo is of the same thing.
  @State private var subject: CaptureSubject
  private let source: any PhotoSource
  /// The lock can cover the app once it is in front again, and then the camera stays off.
  @Environment(AppLockKeeper.self) private var lock
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.openURL) private var openURL

  init(
    subject: CaptureSubject, source: any PhotoSource, reader: any LabelTextReader,
    asker: any LabelAsker, recogniser: any FoodRecogniser, chooser: any FoodChooser,
    library: FoodLibrary, taker: FoodTaker,
    typeIt: @escaping @MainActor () -> Void
  ) {
    self.source = source
    self.taker = taker
    self.typeIt = typeIt
    _keeper = State(initialValue: CaptureKeeper(source: source))
    _label = State(initialValue: LabelKeeper(reader: reader, asker: asker))
    _photo = State(
      initialValue: PhotoKeeper(recogniser: recogniser, library: library, chooser: chooser))
    _subject = State(initialValue: subject)
  }

  private var isCameraOn: Bool {
    scenePhase == .active && !lock.lock.isCovered && keeper.needsCamera
  }

  var body: some View {
    // Not a `Group`, which would start the task again with each thing shown.
    ZStack {
      if case .taken(let picture) = keeper.phase {
        let taken = TakenPhoto(
          picture: picture, used: keeper.dropPicture, retake: retake, typeIt: typeInstead)
        if showsMeal {
          PhotoResultScreen(taker: taker, photo: photo, label: label, taken: taken)
        } else {
          LabelResultScreen(taker: taker, label: label, taken: taken)
        }
      } else {
        camera
        if keeper.phase == .finishing {
          finishing.background(Theme.surface.color)
        }
      }
    }
    .themed()
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .task(id: isCameraOn) { if isCameraOn { await keeper.watch() } }
    // Only beside the real camera, so that a scripted test asks nothing of the phone's model.
    .task { if source is CameraPhotoSource { await OnDeviceModel.stayReady() } }
    .onChange(of: keeper.phase) { old, new in sayPhase(new, after: old) }
    // As a photo taken under Label says when it is taken.
    .onChange(of: label.foundPanel) { _, found in
      if found { say(LabelResultScreen.readingWords) }
    }
    .onChange(of: keeper.failed) { _, failed in
      if failed { say(Self.failedWords) }
    }
  }

  /// Whether a photo taken is shown as one of a meal: one taken under Food is, until it is found
  /// to show a nutrition panel.
  private var showsMeal: Bool { subject == .food && !label.foundPanel }

  private var title: String {
    if label.proposal != nil { return "Check the label" }
    switch keeper.phase {
    case .finishing, .taken: if showsMeal { return "Check your meal" }
    case .starting, .ready, .refused, .unavailable, .taking: break
    }
    return "Log a meal"
  }

  /// What the photo's own screen shows while it waits, before there is a photo to give it.
  @ViewBuilder private var finishing: some View {
    if subject == .food {
      PhotoResultScreen.checking(nil, taker: taker)
    } else {
      LabelResultScreen.reading(typeIt: typeInstead)
    }
  }

  private var camera: some View {
    VStack(spacing: 8) {
      // While the shot is finished only the finder is left, under the waiting screen: VoiceOver
      // can reach a control that is merely covered. The finder stays, as taking the preview away
      // then could disturb the camera.
      if keeper.phase != .finishing {
        // Only the words change with it, so the camera runs on.
        SubjectSwitch(subject: $subject)
          .disabled(keeper.phase == .taking)
          // More than between what is under it, as in the mockup.
          .padding(.bottom, 6)
      }
      // Gives way to large text, so that the buttons stay.
      finder
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(.rect(cornerRadius: Theme.corner))
        .overlay { if keeper.phase == .taking { holdStill } }
      if keeper.phase != .finishing {
        if keeper.failed {
          PinnedNote(words: Self.failedWords)
        }
        mainButton
        SecondButton(title: "Type it in", action: typeInstead)
          .accessibilityIdentifier("captureTypeIt")
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  /// On a ground of its own, so that it can be read over any picture.
  private var holdStill: some View {
    Text(Self.holdStillWords)
      .font(.title2.bold())
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.5)
      .padding(12)
      .background(Theme.surface.color, in: .rect(cornerRadius: Theme.corner))
      .padding(12)
  }

  private func retake() {
    label.draft.retake()
    photo.draft.retake()
    keeper.retake()
  }

  private func typeInstead() {
    label.draft.discard()
    photo.draft.discard()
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
    case .ready, .taking, .finishing:
      preview
        .accessibilityHidden(true)
        .overlay { CornerMarks().padding(16) }
        // Laid over the preview, not made of it, so that it can go while the preview stays. There
        // is none while the shot is finished, as hiding did not keep what is covered from
        // VoiceOver.
        .overlay {
          if keeper.phase != .finishing {
            Color.clear
              .accessibilityElement()
              .accessibilityLabel(subject.finderWords)
          }
        }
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
  private static let holdStillWords = "Hold still"
  private static let failedWords = "That didn't work. Try again."

  private func sayPhase(_ phase: CaptureKeeper.Phase, after old: CaptureKeeper.Phase) {
    switch phase {
    case .refused: say(Self.refusedWords)
    case .unavailable: say(Self.unavailableWords)
    case .taking: say(Self.holdStillWords)
    case .finishing: say(waitingWords)
    // Not again when it was said while the file was made, or when the bytes are dropped.
    case .taken:
      if case .taken = old { break }
      if old != .finishing { say(waitingWords) }
    case .starting, .ready: break
    }
  }

  private func say(_ words: String) {
    announce(words, unlessCoveredBy: lock)
  }

  private var waitingWords: String {
    subject == .food ? PhotoResultScreen.checkingWords : LabelResultScreen.readingWords
  }
}

/// The switch between the two things a photo can be of. A segmented control of UIKit's, as a
/// `Picker` of that style is too short to tap and cannot be made taller.
private struct SubjectSwitch: UIViewRepresentable {
  @Binding var subject: CaptureSubject

  func makeUIView(context: Context) -> UISegmentedControl {
    let control = UISegmentedControl(frame: .zero)
    for (place, each) in CaptureSubject.allCases.enumerated() {
      control.insertSegment(withTitle: each.name, at: place, animated: false)
    }
    control.addAction(
      UIAction { [subject = $subject] action in
        guard let control = action.sender as? UISegmentedControl else { return }
        subject.wrappedValue = CaptureSubject.allCases[control.selectedSegmentIndex]
      }, for: .valueChanged)
    return control
  }

  func updateUIView(_ control: UISegmentedControl, context: Context) {
    control.selectedSegmentIndex = CaptureSubject.allCases.firstIndex(of: subject) ?? 0
    control.isEnabled = context.environment.isEnabled
    // UIKit's own titles are small and do not grow with the phone's text size.
    let body = font(context)
    let chosen = UIFont.systemFont(ofSize: body.pointSize, weight: .semibold)
    control.setTitleTextAttributes([.font: body], for: .normal)
    control.setTitleTextAttributes([.font: chosen], for: .selected)
  }

  func sizeThatFits(
    _ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context
  ) -> CGSize? {
    CGSize(
      width: proposal.width ?? uiView.intrinsicContentSize.width,
      height: max(44, font(context).lineHeight + 16))
  }

  /// The body font, held to a size at which both words still fit side by side.
  private func font(_ context: Context) -> UIFont {
    let size = min(context.environment.dynamicTypeSize, .accessibility3)
    return .preferredFont(
      forTextStyle: .body,
      compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size)))
  }
}

/// The four corners to line the photo up in, as in the mockup.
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
