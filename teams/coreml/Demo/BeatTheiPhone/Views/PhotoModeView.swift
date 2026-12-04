import PhotosUI
import SwiftUI

/// Stage content in photo mode (Simulator, or the backup plan on stage).
struct PhotoModeStage: View {
    let isAnalyzing: Bool

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
                .foregroundStyle(Theme.teal)
            Text("Pick a photo of a hand")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("Same model, same Vision request, just a still image.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .opacity(isAnalyzing ? 0.4 : 1)
    }
}

/// "Pick a photo" button. Runs one round with the picked photo.
struct PhotoPickButton: View {
    let model: GameViewModel
    @State private var item: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            BigButtonLabel(title: "Pick a photo", systemImage: "photo")
        }
        .bigButtonStyle()
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            item = nil
            Task { await model.pickPhoto(newItem) }
        }
    }
}
