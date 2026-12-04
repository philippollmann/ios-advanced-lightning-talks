@preconcurrency import AVFoundation
import CoreImage
import Foundation

/// A camera frame frozen for the result screen: upright (and mirrored for the front camera,
/// like the selfie preview), in the same coordinate space as `detection.normalizedRect`.
struct CapturedFrame: Sendable {
    /// The hand the round counts (the most confident one).
    let detection: Detection
    /// Any other hands in the same frame. Shown, but they don't count.
    let otherHands: [Detection]
    let image: CGImage
}

/// Owns the `AVCaptureSession` and runs every frame through the `Detector`.
///
/// Threading (nothing here touches the main thread):
/// - `sessionQueue`: configures, starts and stops the session (these calls block).
/// - `visionQueue`: receives frames and runs Vision on them, one at a time.
///
/// `@unchecked Sendable`: the session is only configured on `sessionQueue`, frames only arrive on
/// `visionQueue`, and the snapshot state shared between threads is guarded by `lock`.
final class CameraController: NSObject, @unchecked Sendable {

    /// How the raw buffer must be turned so the hand is upright in portrait. The raw buffer is
    /// always landscape. Vision must know this, or the model sees a sideways hand.
    /// - Front camera: `.leftMirrored` (rotated and mirrored, like a selfie).
    /// - Back camera: `.right` (rotated 90° clockwise, not mirrored).
    /// Verify on a device: the live box must sit on the hand.
    static func visionOrientation(for position: AVCaptureDevice.Position) -> CGImagePropertyOrientation {
        position == .back ? .right : .leftMirrored
    }

    static var isCameraAvailable: Bool {
        device(at: .front) != nil
    }

    /// Both a front and a back camera exist, so the switch button makes sense.
    static var canSwitchCamera: Bool {
        device(at: .front) != nil && device(at: .back) != nil
    }

    private static func device(at position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    let session = AVCaptureSession()
    /// One result per processed frame. Only the newest is buffered: the UI never lags behind.
    let frames: AsyncStream<DetectorOutput>

    private let continuation: AsyncStream<DetectorOutput>.Continuation
    private let detector: Detector
    private let sessionQueue = DispatchQueue(label: "BeatTheiPhone.camera.session")
    private let visionQueue = DispatchQueue(label: "BeatTheiPhone.camera.vision", qos: .userInitiated)
    private let ciContext = CIContext()
    private var isConfigured = false // sessionQueue only
    private var position: AVCaptureDevice.Position = .front // sessionQueue only
    private var videoInput: AVCaptureDeviceInput? // sessionQueue only
    private var videoOutput: AVCaptureVideoDataOutput? // sessionQueue only

    private struct Snapshots {
        var isCapturing = false
        var best: (detection: Detection, otherHands: [Detection], buffer: CVPixelBuffer,
                   orientation: CGImagePropertyOrientation)?
    }
    private let lock = NSLock()
    private var snapshots = Snapshots() // guarded by lock

    init(detector: Detector) {
        self.detector = detector
        (frames, continuation) = AsyncStream.makeStream(of: DetectorOutput.self, bufferingPolicy: .bufferingNewest(1))
        super.init()
    }

    // MARK: Session

    func start() {
        sessionQueue.async { [self] in
            if !isConfigured { configure() }
            if isConfigured, !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .hd1280x720
        guard let device = Self.device(at: position),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
        videoInput = input

        let output = AVCaptureVideoDataOutput()
        // Drop frames that arrive while Vision is still busy instead of queueing them up.
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: visionQueue)
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        videoOutput = output

        keepBuffersRaw()
        isConfigured = true
    }

    /// Keep the buffers raw (not rotated, not mirrored). We tell Vision the orientation instead.
    /// A new input means a new connection, so this runs again after every camera switch.
    private func keepBuffersRaw() {
        if let connection = videoOutput?.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    /// Switches between the front and back camera. Returns `false` if the camera can't be used;
    /// then the old one keeps running.
    func setPosition(_ newPosition: AVCaptureDevice.Position) async -> Bool {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                continuation.resume(returning: switchInput(to: newPosition))
            }
        }
    }

    private func switchInput(to newPosition: AVCaptureDevice.Position) -> Bool { // sessionQueue only
        guard newPosition != position else { return true }
        // Not configured yet: `configure()` picks up the new position when the session starts.
        guard isConfigured, let oldInput = videoInput else {
            position = newPosition
            return true
        }
        guard let device = Self.device(at: newPosition),
              let newInput = try? AVCaptureDeviceInput(device: device) else { return false }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.removeInput(oldInput)
        guard session.canAddInput(newInput) else {
            session.addInput(oldInput)
            return false
        }
        session.addInput(newInput)
        videoInput = newInput
        position = newPosition
        keepBuffersRaw()
        return true
    }

    // MARK: Snapshots for the result screen

    /// Start collecting the most confident frame (the 0.6 s window after "Shoot!").
    func beginCapture() {
        lock.withLock {
            snapshots.isCapturing = true
            snapshots.best = nil
        }
    }

    /// Stop collecting and return the best frame of the window, if any hand was confident enough.
    func endCapture() -> CapturedFrame? {
        let best = lock.withLock {
            let best = snapshots.best
            snapshots.isCapturing = false
            snapshots.best = nil
            return best
        }
        return best.flatMap { render($0.detection, $0.otherHands, $0.buffer, $0.orientation) }
    }

    /// Abort a capture window without rendering anything.
    func cancelCapture() {
        lock.withLock {
            snapshots.isCapturing = false
            snapshots.best = nil
        }
    }

    private func render(_ detection: Detection, _ otherHands: [Detection], _ buffer: CVPixelBuffer,
                        _ orientation: CGImagePropertyOrientation) -> CapturedFrame? {
        // Apply the same orientation Vision used, so the box coordinates fit the image as-is.
        let image = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        guard let cgImage = ciContext.createCGImage(image, from: image.extent) else { return nil }
        return CapturedFrame(detection: detection, otherHands: otherHands, image: cgImage)
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Runs on `visionQueue`. `perform` is synchronous, so only one request is ever in flight;
    /// frames that arrive meanwhile are skipped by AVFoundation (`alwaysDiscardsLateVideoFrames`).
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // Ask the frame's own connection which camera it came from. Right after a switch, a frame
        // from the old camera can still be in flight; this way it gets its own orientation.
        let input = connection.inputPorts.first?.input as? AVCaptureDeviceInput
        let orientation = Self.visionOrientation(for: input?.device.position ?? .front)
        let result = detector.detect(pixelBuffer: pixelBuffer, orientation: orientation)

        if let detection = result.detection, detection.isConfident {
            lock.withLock {
                if snapshots.isCapturing, detection.confidence > (snapshots.best?.detection.confidence ?? 0) {
                    snapshots.best = (detection, Array(result.detections.dropFirst()), pixelBuffer, orientation)
                }
            }
        }
        continuation.yield(result)
    }
}
