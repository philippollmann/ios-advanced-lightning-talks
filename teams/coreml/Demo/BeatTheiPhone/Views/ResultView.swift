import SwiftUI

/// Frozen frame with the box, both moves, the winner and "Next round".
struct ResultView: View {
    let result: GameViewModel.RoundResult
    let onNext: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Theme.stage
                if let image = result.image {
                    StillImageWithBox(image: image, detection: result.detection, otherHands: result.otherHands,
                                      fill: result.fillsStage)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.stageCorner))
            .frame(maxHeight: .infinity)

            if let detection = result.detection, let outcome = result.outcome {
                HStack(alignment: .center, spacing: 12) {
                    MoveColumn(title: "You", move: detection.move)
                    Text("vs")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.secondary)
                    MoveColumn(title: "iPhone", move: result.iPhoneMove)
                }
                Text(outcome.title)
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(color(for: outcome))
            } else {
                Text("✋")
                    .font(.system(size: 72))
                Text("Show your hand!")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.orange)
                Text(result.failure.map { "Vision error: \($0)" }
                     ?? "No hand found with 60 % confidence. This round doesn't count.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button(action: onNext) {
                BigButtonLabel(title: "Next round", systemImage: "arrow.clockwise")
            }
            .bigButtonStyle()
        }
    }

    private func color(for outcome: Outcome) -> Color {
        switch outcome {
        case .playerWins: Theme.teal
        case .iPhoneWins: Theme.orange
        case .draw: .white
        }
    }
}

private struct MoveColumn: View {
    let title: String
    let move: Move

    var body: some View {
        VStack(spacing: 2) {
            Text(move.emoji)
                .font(.system(size: 76))
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(move.displayName)")
    }
}
