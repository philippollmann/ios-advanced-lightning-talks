import Foundation

/// One of the three moves.
///
/// Label names in the dataset (Roboflow "rock-paper-scissors-sxsw" v14, CreateML export,
/// `TrainingData/train/_annotations.createml.json`):
///
///     train: "Paper": 1349, "Rock": 1924, "Scissors": 1337
///     valid: "Paper": 139,  "Rock": 141,  "Scissors": 120
///     test:  "Paper": 72,   "Rock": 65,   "Scissors": 67
///
/// (output of `swift Scripts/train.swift --labels-only`)
///
/// The app never relies on the exact spelling: labels are read from the Vision observations
/// at runtime and normalized (trimmed + lowercased) before they are mapped to a `Move`.
enum Move: String, CaseIterable, Sendable {
    case rock
    case paper
    case scissors

    /// Maps a model label to a move. Unknown labels return `nil` and are ignored.
    init?(label: String) {
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.init(rawValue: normalized)
    }

    /// The move this one beats.
    var beats: Move {
        switch self {
        case .rock: .scissors
        case .paper: .rock
        case .scissors: .paper
        }
    }

    /// The move that beats this one.
    var beatenBy: Move {
        switch self {
        case .rock: .paper
        case .paper: .scissors
        case .scissors: .rock
        }
    }

    var emoji: String {
        switch self {
        case .rock: "✊"
        case .paper: "✋"
        case .scissors: "✌️"
        }
    }

    var displayName: String { rawValue.capitalized }

    static func random() -> Move {
        allCases.randomElement() ?? .rock
    }
}
