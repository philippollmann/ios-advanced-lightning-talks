import CoreML
import Foundation
import Synchronization
import UIKit
import Vision

/// Loads the Core ML model and runs it through Vision.
///
/// Not tied to the main actor: the camera calls it on its own serial Vision queue, photo mode
/// calls it from a detached task. The single `VNCoreMLRequest` is reused for every frame and
/// guarded by a `Mutex`, so two callers can never run it at the same time.
final class Detector: Sendable {

    enum LoadError: Error {
        case modelMissing
    }

    private let request: Mutex<VNCoreMLRequest>

    // `sending`: the caller hands the model over, so the request built from it can move into the Mutex.
    private init(visionModel: sending VNCoreMLModel) {
        let request = VNCoreMLRequest(model: visionModel)
        // The training images were stretched to 640×640, so we stretch the input the same way
        // instead of cropping it. Cropping (.centerCrop) could cut the hand out of the frame.
        request.imageCropAndScaleOption = .scaleFill
        self.request = Mutex(request)
    }

    /// Loads `RPSDetector.mlmodelc` from the app bundle.
    ///
    /// We look the model up by name instead of using the generated class, so the project
    /// still builds before anybody has trained and added `RPSDetector.mlmodel`.
    /// With the model in the target, this is the one-liner from the slides:
    ///
    ///     let visionModel = try VNCoreMLModel(for: RPSDetector(configuration: .init()).model)
    ///
    /// Xcode compiles `RPSDetector.mlmodel` into `RPSDetector.mlmodelc` at build time.
    static func load() async throws -> Detector {
        guard let url = Bundle.main.url(forResource: "RPSDetector", withExtension: "mlmodelc") else {
            throw LoadError.modelMissing
        }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all // CPU, GPU and Neural Engine: Core ML picks the fastest.
        let model = try await MLModel.load(contentsOf: url, configuration: configuration)
        if let labels = model.modelDescription.classLabels {
            print("RPSDetector class labels:", labels)
        }
        let visionModel = try VNCoreMLModel(for: model)
        return Detector(visionModel: visionModel)
    }

    /// One live camera frame. `orientation` tells Vision how the raw buffer is rotated/mirrored,
    /// so the model sees an upright hand (see `CameraController.visionOrientation(for:)`).
    func detect(pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> DetectorOutput {
        run(VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation, options: [:]))
    }

    /// A still photo. The orientation comes from the `UIImage` (photos are often stored rotated).
    func detect(image: UIImage) -> DetectorOutput {
        guard let cgImage = image.cgImage else { return .empty }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return run(VNImageRequestHandler(cgImage: cgImage, orientation: orientation))
    }

    private func run(_ handler: VNImageRequestHandler) -> DetectorOutput {
        request.withLock { request in
            let start = ContinuousClock.now
            do {
                try handler.perform([request])
            } catch {
                print("Vision request failed:", error)
                return DetectorOutput(detections: [], inferenceMilliseconds: 0, failure: error.localizedDescription)
            }
            let milliseconds = (ContinuousClock.now - start) / .milliseconds(1)

            // An object detector returns one VNRecognizedObjectObservation per object it found
            // (here: per hand), each a box plus labels sorted by confidence.
            // Labels we don't know are skipped.
            let observations = request.results as? [VNRecognizedObjectObservation] ?? []
            let detections = observations
                .compactMap { observation -> Detection? in
                    guard let label = observation.labels.first?.identifier,
                          let move = Move(label: label) else { return nil }
                    return Detection(
                        move: move,
                        confidence: observation.confidence,
                        normalizedRect: observation.boundingBox // origin bottom-left!
                    )
                }
            return DetectorOutput(detections: Detection.distinctHands(detections), inferenceMilliseconds: milliseconds)
        }
    }
}

extension CGImagePropertyOrientation {
    /// UIKit and Image I/O use different enums for the same eight orientations.
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
