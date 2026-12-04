import Foundation

/// Who won a round.
enum Outcome: Sendable, Equatable {
    case playerWins
    case iPhoneWins
    case draw

    var title: String {
        switch self {
        case .playerWins: "You win!"
        case .iPhoneWins: "iPhone wins!"
        case .draw: "Draw"
        }
    }
}

/// Pure game logic and tuning constants. No UI, no camera: easy to unit-test.
enum GameRules {
    /// Detections below this confidence don't count.
    static let minimumConfidence: Float = 0.6
    /// Boxes below this confidence aren't drawn at all. Between this and `minimumConfidence`
    /// they are drawn dashed: the model sees something, but it doesn't count.
    static let minimumDisplayConfidence: Float = 0.3
    /// Two boxes that overlap more than this (IoU) are treated as the same hand.
    static let sameHandOverlap: CGFloat = 0.5
    /// Time per countdown step (3, 2, 1, Shoot!).
    static let countdownStep: Duration = .milliseconds(450)
    /// After "Shoot!" we collect detections this long and keep the most confident one.
    static let captureWindow: Duration = .milliseconds(600)

    static func outcome(player: Move, iPhone: Move) -> Outcome {
        if player == iPhone { return .draw }
        return player.beats == iPhone ? .playerWins : .iPhoneWins
    }
}

/// Player : iPhone.
struct Score: Equatable, Sendable {
    var player = 0
    var iPhone = 0

    mutating func record(_ outcome: Outcome) {
        switch outcome {
        case .playerWins: player += 1
        case .iPhoneWins: iPhone += 1
        case .draw: break
        }
    }
}
