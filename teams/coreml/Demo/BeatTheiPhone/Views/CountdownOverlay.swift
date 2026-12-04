import SwiftUI

/// 3 → 2 → 1 → Shoot!, huge and centered.
struct CountdownOverlay: View {
    let phase: GameViewModel.Phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var text: String? {
        switch phase {
        case .countdown(let step): "\(step)"
        case .shoot: "Shoot!"
        default: nil
        }
    }

    private var transition: AnyTransition {
        // Reduce Motion: a plain fade instead of scaling.
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .scale(scale: 1.8).combined(with: .opacity),
                removal: .scale(scale: 0.6).combined(with: .opacity)
            )
    }

    var body: some View {
        ZStack {
            if let text {
                Text(text)
                    .font(.system(size: text.count > 1 ? 96 : 180, weight: .black, design: .rounded))
                    .foregroundStyle(phase == .shoot ? Theme.orange : .white)
                    .shadow(color: .black.opacity(0.6), radius: 12)
                    .id(text) // new identity per step → the transition runs every time
                    .transition(transition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(text == nil ? Color.clear : Theme.navy.opacity(0.3))
        .animation(.easeOut(duration: 0.25), value: text)
        .allowsHitTesting(false)
        .accessibilityLabel(text ?? "")
    }
}

#Preview {
    CountdownOverlay(phase: .countdown(3))
        .background(.black)
}
