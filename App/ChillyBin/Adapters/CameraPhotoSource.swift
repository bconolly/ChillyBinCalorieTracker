import AVFoundation
import Foundation
import Tracking

/// The back camera. No sound is taken, no place is put in the picture, and the picture is only
/// ever held in memory.
final class CameraPhotoSource: PhotoSource, @unchecked Sendable {
  /// Also shown by the preview.
  let session = AVCaptureSession()
  /// Starting and stopping the session block, and everything below is touched only here.
  private let queue = DispatchQueue(label: "camera")
  private let output = AVCapturePhotoOutput()
  private var rotation: AVCaptureDevice.RotationCoordinator?
  private var isConfigured = false
  /// Who is listening. Only the latest may start or stop the camera, as an earlier one can end
  /// after a later one has begun.
  private var listener: (id: UUID, states: AsyncStream<CameraState>.Continuation)?
  /// Held until each is done, as the output may not keep its delegate.
  private var shots: Set<Shot> = []

  private struct NoPhoto: Error {}

  init() {
    observe(AVCaptureSession.wasInterruptedNotification) { camera, _ in
      camera.tell(.unavailable)
    }
    observe(AVCaptureSession.interruptionEndedNotification) { camera, _ in
      camera.queue.async { camera.startAgain() }
    }
    observe(AVCaptureSession.runtimeErrorNotification) { camera, error in
      camera.recover(from: error)
    }
  }

  func states() -> AsyncStream<CameraState> {
    let (stream, states) = AsyncStream.makeStream(of: CameraState.self)
    let id = UUID()
    queue.async { self.listener = (id, states) }
    states.onTermination = { _ in self.queue.async { self.stop(id) } }
    Task {
      // Asks only where it has not been answered. Without a camera there is nothing to ask for.
      let isAllowed =
        Self.camera() == nil ? true : await AVCaptureDevice.requestAccess(for: .video)
      queue.async { self.start(id, isAllowed: isAllowed) }
    }
    return stream
  }

  func photo(captured: @escaping @Sendable () -> Void) async throws -> Data {
    let signal = ShotSignal(captured)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        queue.async { self.shoot(continuation, signal) }
      }
    } onCancel: {
      signal.giveUp()
    }
  }

  private func shoot(_ continuation: CheckedContinuation<Data, any Error>, _ signal: ShotSignal) {
    // Asking for a photo with no live connection ends the app. A photo that was given up on is
    // still being taken, and another is not asked for over it.
    guard shots.isEmpty, session.isRunning, let connection = output.connection(with: .video),
      connection.isActive
    else { return continuation.resume(throwing: NoPhoto()) }
    // The way up the phone is held, which may be on its side for a wide packet.
    if let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
      connection.isVideoRotationAngleSupported(angle)
    {
      connection.videoRotationAngle = angle
    }
    let settings = AVCapturePhotoSettings()
    settings.maxPhotoDimensions = output.maxPhotoDimensions
    let shot = Shot(signal: signal) { shot, result in
      self.queue.async { self.shots.remove(shot) }
      continuation.resume(with: result)
    }
    shots.insert(shot)
    output.capturePhoto(with: settings, delegate: shot)
  }

  private func start(_ id: UUID, isAllowed: Bool) {
    guard listener?.id == id else { return }
    guard isAllowed else { return tell(.refused) }
    if !isConfigured { isConfigured = configure() }
    if isConfigured { session.startRunning() }
    tellWhetherReady()
  }

  /// The one judge of whether a photo can be taken.
  private func tellWhetherReady() {
    tell(session.isRunning && !session.isInterrupted ? .ready : .unavailable)
  }

  /// Does nothing when nobody is listening, so that the camera stays off.
  private func startAgain() {
    guard listener != nil else { return }
    session.startRunning()
    tellWhetherReady()
  }

  private func stop(_ id: UUID) {
    guard listener?.id == id else { return }
    listener = nil
    session.stopRunning()
  }

  private func tell(_ state: CameraState) {
    queue.async { self.listener?.states.yield(state) }
  }

  private func recover(from error: AVError.Code?) {
    queue.async {
      // Only this one passes by itself. Starting again after others could go round for ever.
      guard error == .mediaServicesWereReset else { return self.tell(.unavailable) }
      self.startAgain()
    }
  }

  private func observe(
    _ name: Notification.Name,
    _ act: @escaping @Sendable (CameraPhotoSource, AVError.Code?) -> Void
  ) {
    _ = NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) {
      [weak self] note in
      guard let self else { return }
      act(self, (note.userInfo?[AVCaptureSessionErrorKey] as? AVError)?.code)
    }
  }

  /// The camera that focuses closest for small print. The ones made of several lenses change to
  /// the ultra wide one by themselves near a packet.
  private static func camera() -> AVCaptureDevice? {
    AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera],
      mediaType: .video, position: .back
    ).devices.first
  }

  private func configure() -> Bool {
    guard let device = Self.camera(), let input = try? AVCaptureDeviceInput(device: device)
    else { return false }
    session.beginConfiguration()
    session.sessionPreset = .photo
    let fits = session.canAddInput(input) && session.canAddOutput(output)
    if fits {
      session.addInput(input)
      session.addOutput(output)
    }
    session.commitConfiguration()
    guard fits else { return false }
    // After the commit, which is when the format in use is known.
    focus(device)
    askForSize(of: device)
    rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
    return true
  }

  private func focus(_ device: AVCaptureDevice) {
    // Left as it comes when the camera can't be set up, which still takes photos.
    guard (try? device.lockForConfiguration()) != nil else { return }
    defer { device.unlockForConfiguration() }
    if device.isFocusModeSupported(.continuousAutoFocus) {
      device.focusMode = .continuousAutoFocus
    }
    // A camera of several lenses starts at the ultra wide view. This gives the usual one.
    if let usual = device.virtualDeviceSwitchOverVideoZoomFactors.first {
      device.videoZoomFactor = CGFloat(usual.doubleValue)
    }
  }

  private func askForSize(of device: AVCaptureDevice) {
    let offered = device.activeFormat.supportedMaxPhotoDimensions.map {
      PictureSize(width: Int($0.width), height: Int($0.height))
    }
    guard let best = PictureSize.best(of: offered) else { return }
    output.maxPhotoDimensions = CMVideoDimensions(
      width: Int32(best.width), height: Int32(best.height))
  }
}

/// Waits for one photo. The system calls these one at a time.
private final class Shot: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
  private var data: Data?
  private let signal: ShotSignal
  private let done: @Sendable (Shot, Result<Data, any Error>) -> Void

  private struct NoData: Error {}

  init(
    signal: ShotSignal, done: @escaping @Sendable (Shot, Result<Data, any Error>) -> Void
  ) {
    self.signal = signal
    self.done = done
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings
  ) {
    signal.captured()
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
    error: (any Error)?
  ) {
    if error == nil { data = photo.fileDataRepresentation() }
  }

  /// Always the last call, so the one that answers.
  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?
  ) {
    done(self, data.map { .success($0) } ?? .failure(error ?? NoData()))
  }
}
