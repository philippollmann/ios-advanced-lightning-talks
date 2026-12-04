import AVFoundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

/// Everything the UI shows. Lives on the main actor; camera and Vision work happens elsewhere
/// and arrives here as small `Sendable` values (`DetectorOutput`, `CapturedFrame`).
@Observable
@MainActor
final class GameViewModel {

    enum ModelState: Equatable {
        case loading
        case ready
        case missing
        case failed(String)
    }

    enum CameraAccess: Equatable {
        case unknown
        case authorized
        case denied
        /// No camera at all (the iOS Simulator).
        case unavailable
    }

    enum InputMode: String, CaseIterable, Identifiable {
        case camera = "Camera"
        case photo = "Photo"
        var id: Self { self }
    }

    struct RoundResult: Equatable {
        /// Frozen camera frame or picked photo, upright.
        let image: UIImage?
        /// Camera frames fill the stage like the preview; photos are shown whole.
        let fillsStage: Bool
        /// `nil` → "Show your hand!" and the round doesn't count.
        let detection: Detection?
        /// Other hands in the picture: drawn dashed, they don't count.
        var otherHands: [Detection] = []
        let iPhoneMove: Move
        let outcome: Outcome?
        /// Vision error, if the detector failed instead of simply finding no hand.
        var failure: String?
    }

    enum Phase: Equatable {
        case idle
        /// 3, 2, 1
        case countdown(Int)
        /// "Shoot!" is on screen while the capture window is open.
        case shoot
        case analyzingPhoto
        case result(RoundResult)
    }

    // MARK: State

    private(set) var modelState: ModelState = .loading
    private(set) var cameraAccess: CameraAccess = .unknown
    private(set) var inputMode: InputMode = .camera
    private(set) var cameraPosition: AVCaptureDevice.Position = .front
    private(set) var isSwitchingCamera = false
    var showDebug = true
    private(set) var phase: Phase = .idle
    private(set) var score = Score()
    /// Every hand in the most recent camera frame, most confident first (for the live overlay).
    private(set) var liveDetections: [Detection] = []
    /// Inference time of the most recent processed frame.
    private(set) var inferenceMilliseconds: Double?
    /// Bumps on every countdown step. Drives the haptics.
    private(set) var countdownTick = 0

    private(set) var camera: CameraController?
    private var detector: Detector?
    private var isAppActive = true
    private var roundTask: Task<Void, Never>?

    var isCameraMode: Bool { inputMode == .camera && cameraAccess != .unavailable }
    var canUseCamera: Bool { cameraAccess == .authorized }
    var canSwitchCamera: Bool { isCameraMode && canUseCamera && CameraController.canSwitchCamera }

    // MARK: Start-up

    func start() async {
        guard modelState == .loading else { return }
        do {
            // MLModel loading takes a moment; run it off the main actor.
            let detector = try await Task.detached(priority: .userInitiated) {
                try await Detector.load()
            }.value
            self.detector = detector
            modelState = .ready
        } catch Detector.LoadError.modelMissing {
            modelState = .missing
            return
        } catch {
            modelState = .failed(error.localizedDescription)
            return
        }
        await setUpCamera()
    }

    private func setUpCamera() async {
        guard CameraController.isCameraAvailable, let detector else {
            cameraAccess = .unavailable
            inputMode = .photo
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraAccess = .authorized
        case .notDetermined:
            cameraAccess = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
        default:
            cameraAccess = .denied
        }
        guard cameraAccess == .authorized else { return }

        let camera = CameraController(detector: detector)
        self.camera = camera
        Task { [weak self] in
            for await output in camera.frames {
                self?.handle(output)
            }
        }
        updateCameraRunning()
    }

    // MARK: Inputs from the UI

    func setInputMode(_ mode: InputMode) {
        guard mode != inputMode, cameraAccess != .unavailable else { return }
        inputMode = mode
        backToStart()
        updateCameraRunning()
    }

    /// Front ↔ back camera. Only between rounds, so a round never mixes two cameras.
    func switchCamera() {
        guard canSwitchCamera, phase == .idle, !isSwitchingCamera, let camera else { return }
        let newPosition: AVCaptureDevice.Position = cameraPosition == .front ? .back : .front
        isSwitchingCamera = true
        backToStart()
        Task {
            if await camera.setPosition(newPosition) {
                cameraPosition = newPosition
            }
            liveDetections = []
            isSwitchingCamera = false
        }
    }

    func scenePhaseChanged(_ scenePhase: ScenePhase) {
        switch scenePhase {
        case .active: isAppActive = true
        case .background: isAppActive = false
        default: return // .inactive (e.g. Control Center): keep running
        }
        updateCameraRunning()
    }

    func play() {
        guard phase == .idle, isCameraMode, !isSwitchingCamera, let camera else { return }
        roundTask = Task {
            for step in [3, 2, 1] {
                phase = .countdown(step)
                countdownTick += 1
                try? await Task.sleep(for: GameRules.countdownStep)
                guard !Task.isCancelled else { return }
            }
            // "Shoot!": the iPhone decides now, before it has seen the hand. Fair play.
            let iPhoneMove = Move.random()
            phase = .shoot
            countdownTick += 1
            camera.beginCapture()
            try? await Task.sleep(for: GameRules.captureWindow)
            let frame = await Task.detached { camera.endCapture() }.value
            guard !Task.isCancelled else { return }
            finishRound(frame: frame, iPhoneMove: iPhoneMove)
        }
    }

    func pickPhoto(_ item: PhotosPickerItem) async {
        guard let detector else { return }
        backToStart()
        phase = .analyzingPhoto
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            phase = .idle
            return
        }
        let output = await Task.detached(priority: .userInitiated) {
            detector.detect(image: image)
        }.value
        inferenceMilliseconds = output.inferenceMilliseconds
        let detection = output.detection.flatMap { $0.isConfident ? $0 : nil }
        // The counted hand gets the solid box; every other hand is drawn dashed.
        let otherHands = detection == nil ? output.detections : Array(output.detections.dropFirst())
        showResult(image: image, fillsStage: false, detection: detection, otherHands: otherHands,
                   iPhoneMove: .random(), failure: output.failure)
    }

    func nextRound() {
        backToStart()
    }

    func reset() {
        score = Score()
        backToStart()
    }

    // MARK: Internals

    private func handle(_ output: DetectorOutput) {
        inferenceMilliseconds = output.inferenceMilliseconds
        if case .result = phase { return } // keep the frozen frame on screen
        guard isCameraMode else { return }
        liveDetections = output.detections
    }

    private func finishRound(frame: CapturedFrame?, iPhoneMove: Move) {
        showResult(
            image: frame.map { UIImage(cgImage: $0.image) },
            fillsStage: true,
            detection: frame?.detection,
            otherHands: frame?.otherHands ?? [],
            iPhoneMove: iPhoneMove
        )
    }

    private func showResult(image: UIImage?, fillsStage: Bool, detection: Detection?,
                            otherHands: [Detection] = [], iPhoneMove: Move, failure: String? = nil) {
        let outcome = detection.map { GameRules.outcome(player: $0.move, iPhone: iPhoneMove) }
        if let outcome { score.record(outcome) }
        phase = .result(RoundResult(
            image: image,
            fillsStage: fillsStage,
            detection: detection,
            otherHands: otherHands,
            iPhoneMove: iPhoneMove,
            outcome: outcome,
            failure: failure
        ))
    }

    private func backToStart() {
        roundTask?.cancel()
        roundTask = nil
        camera?.cancelCapture()
        liveDetections = []
        phase = .idle
    }

    private func updateCameraRunning() {
        guard let camera else { return }
        if isAppActive && isCameraMode && canUseCamera {
            camera.start()
        } else {
            camera.stop()
            liveDetections = []
        }
    }
}
