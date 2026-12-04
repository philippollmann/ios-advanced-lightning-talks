import CoreGraphics

/// One detected hand. A small `Sendable` value, so it can travel from the
/// Vision queue to the main actor safely.
struct Detection: Sendable, Equatable {
    let move: Move
    /// Object confidence from Vision, 0…1.
    let confidence: Float
    /// Bounding box as Vision returns it: normalized (0…1), origin at the BOTTOM-LEFT,
    /// in the coordinate space of the *oriented* image (after the orientation we passed in).
    let normalizedRect: CGRect

    /// e.g. "Rock 94%"
    var label: String {
        "\(move.displayName) \(Int((confidence * 100).rounded()))%"
    }

    var isConfident: Bool { confidence >= GameRules.minimumConfidence }
}

extension Detection {
    /// The hands worth drawing, most confident first: faint boxes are dropped, and so are
    /// second boxes on the same hand. A hand the model isn't sure about can get two boxes with
    /// different labels (Rock 70 %, Paper 35 %); we keep the more confident one.
    static func distinctHands(_ detections: [Detection]) -> [Detection] {
        var hands: [Detection] = []
        for candidate in detections.sorted(by: { $0.confidence > $1.confidence })
        where candidate.confidence >= GameRules.minimumDisplayConfidence {
            let isSameHand = hands.contains {
                BoxGeometry.intersectionOverUnion($0.normalizedRect, candidate.normalizedRect) > GameRules.sameHandOverlap
            }
            if !isSameHand { hands.append(candidate) }
        }
        return hands
    }
}

/// Result of one Vision pass.
struct DetectorOutput: Sendable {
    /// Every hand found, most confident first (see `Detection.distinctHands`).
    let detections: [Detection]
    /// Time spent in `VNImageRequestHandler.perform`, in milliseconds.
    let inferenceMilliseconds: Double
    /// Set when Vision itself failed (not the same as "no hand found").
    var failure: String?

    /// The most confident hand (no 60 % threshold applied yet). The game only plays this one.
    var detection: Detection? { detections.first }

    static let empty = DetectorOutput(detections: [], inferenceMilliseconds: 0)
}
