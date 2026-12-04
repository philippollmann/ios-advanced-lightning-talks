import SwiftUI

struct ContentView: View {
    @State private var model = GameViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
            switch model.modelState {
            case .loading:
                ProgressView("Loading model…")
                    .controlSize(.large)
            case .missing:
                ModelMissingView(detail: nil)
            case .failed(let message):
                ModelMissingView(detail: message)
            case .ready:
                GameView(model: model)
            }
        }
        .task { await model.start() }
        .onChange(of: scenePhase) { _, newPhase in
            model.scenePhaseChanged(newPhase)
        }
        .preferredColorScheme(.dark)
        .tint(Theme.orange)
    }
}

/// Main game screen.
struct GameView: View {
    @Bindable var model: GameViewModel
    @State private var preview = PreviewGeometry()

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                modePicker
                ScoreboardView(score: model.score)
                if case .result(let result) = model.phase {
                    ResultView(result: result, onNext: model.nextRound)
                } else {
                    stage
                    controls
                        .frame(height: 64)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .background(Theme.navy.ignoresSafeArea())
            .navigationTitle("CoreML RPS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .sensoryFeedback(trigger: model.countdownTick) { _, _ in
            model.phase == .shoot ? .impact(weight: .heavy, intensity: 1) : .impact(weight: .medium)
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private var modePicker: some View {
        if model.cameraAccess == .unavailable {
            Label("No camera here (Simulator): photo mode", systemImage: "camera.badge.ellipsis")
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 32)
        } else {
            Picker("Input", selection: Binding(get: { model.inputMode }, set: { model.setInputMode($0) })) {
                ForEach(GameViewModel.InputMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var stage: some View {
        ZStack {
            Theme.stage
            if model.isCameraMode {
                cameraStage
            } else {
                PhotoModeStage(isAnalyzing: model.phase == .analyzingPhoto)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.stageCorner))
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private var cameraStage: some View {
        switch model.cameraAccess {
        case .authorized:
            if let camera = model.camera {
                CameraPreview(session: camera.session, geometry: preview, position: model.cameraPosition)
                    .overlay {
                        LiveDetectionOverlay(detections: model.liveDetections, geometry: preview)
                    }
                    .overlay(alignment: .topTrailing) {
                        if model.showDebug, let ms = model.inferenceMilliseconds {
                            LatencyBadge(milliseconds: ms)
                                .padding(12)
                        }
                    }
                    .overlay {
                        CountdownOverlay(phase: model.phase)
                    }
            }
        case .denied:
            CameraDeniedView()
        case .unknown, .unavailable:
            ProgressView()
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch model.phase {
        case .idle, .countdown, .shoot:
            if model.isCameraMode {
                Button(action: model.play) {
                    BigButtonLabel(title: "Play", systemImage: "hand.raised.fill")
                }
                .bigButtonStyle()
                .disabled(model.phase != .idle || !model.canUseCamera || model.isSwitchingCamera)
            } else {
                PhotoPickButton(model: model)
            }
        case .analyzingPhoto:
            ProgressView("Looking for a hand…")
        case .result:
            EmptyView()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Reset", action: model.reset)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if model.canSwitchCamera {
                Button(action: model.switchCamera) {
                    Label("Switch camera", systemImage: "arrow.triangle.2.circlepath.camera")
                }
                .disabled(model.phase != .idle || model.isSwitchingCamera)
            }
            Toggle(isOn: $model.showDebug) {
                Label("Latency", systemImage: "stopwatch")
            }
            .toggleStyle(.button)
        }
    }
}

/// "You 2 : 1 iPhone"
struct ScoreboardView: View {
    let score: Score

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            column("You", score.player)
            Text(":")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
            column("iPhone", score.iPhone)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func column(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 0) {
            Text("\(value)")
                .font(.system(size: 52, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: value)
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 90)
    }
}

/// "12 ms"
struct LatencyBadge: View {
    let milliseconds: Double

    var body: some View {
        Text("\(Int(milliseconds.rounded())) ms")
            .font(.system(.headline, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(Theme.teal)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.black.opacity(0.6), in: Capsule())
    }
}

/// Shown when the model file has not been added yet.
struct ModelMissingView: View {
    let detail: String?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "brain")
                .font(.system(size: 72))
                .foregroundStyle(Theme.orange)
            Text("Model missing")
                .font(.system(size: 40, weight: .heavy, design: .rounded))
            Text("Add RPSDetector.mlmodel, see README")
                .font(.title3)
                .multilineTextAlignment(.center)
            Text("Train it in Create ML, then drop it into\nBeatTheiPhone/Model/ and run again.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.navy.ignoresSafeArea())
    }
}

/// Camera permission was denied.
struct CameraDeniedView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "video.slash.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.orange)
            Text("Camera access is off")
                .font(.system(.title, design: .rounded, weight: .bold))
            Text("The camera only looks at your hand. Images never leave the device.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.orange)
            Text("Or switch to Photo mode above.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }
}

#Preview("Model missing") {
    ModelMissingView(detail: nil)
        .preferredColorScheme(.dark)
}
