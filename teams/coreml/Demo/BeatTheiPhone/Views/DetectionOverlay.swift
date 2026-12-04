import SwiftUI
import UIKit

/// A bounding box with a "Rock 94%" label. `rect` is in the coordinates of the parent view.
struct DetectionBox: View {
    let rect: CGRect
    let label: String
    var isConfident = true

    var body: some View {
        let color = isConfident ? Theme.teal : Color.white.opacity(0.6)
        let labelInside = rect.minY < 40 // no room above the box: put the label inside

        RoundedRectangle(cornerRadius: 12)
            .stroke(color, style: StrokeStyle(lineWidth: 4, dash: isConfident ? [] : [10, 6]))
            .frame(width: rect.width, height: rect.height)
            .overlay(alignment: .topLeading) {
                Text(label)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.navy)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(color, in: Capsule())
                    .fixedSize()
                    .offset(x: 0, y: labelInside ? 6 : -38)
            }
            .position(x: rect.midX, y: rect.midY)
            .animation(.linear(duration: 0.08), value: rect)
            .allowsHitTesting(false)
            .accessibilityLabel(label)
    }
}

/// Live boxes on top of the camera preview: one per hand the model sees.
struct LiveDetectionOverlay: View {
    let detections: [Detection]
    let geometry: PreviewGeometry

    var body: some View {
        // Identified by rank, so the most confident box glides along with its hand.
        ForEach(Array(detections.enumerated()), id: \.offset) { _, detection in
            if let rect = geometry.viewRect(for: detection) {
                DetectionBox(rect: rect, label: detection.label, isConfident: detection.isConfident)
            }
        }
    }
}

/// A still image (frozen camera frame or photo) with the detected boxes drawn on it.
struct StillImageWithBox: View {
    let image: UIImage
    /// The hand that counts: solid box.
    let detection: Detection?
    /// Other hands: dashed boxes.
    var otherHands: [Detection] = []
    /// `true`: aspect-fill like the live preview. `false`: aspect-fit (whole photo visible).
    let fill: Bool

    var body: some View {
        GeometryReader { proxy in
            // `image.size` is already upright (UIImage applies its orientation),
            // which matches the space Vision reported the box in.
            let imageRect = BoxGeometry.displayedImageRect(imageSize: image.size, in: proxy.size, fill: fill)
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                ForEach(Array(otherHands.enumerated()), id: \.offset) { _, hand in
                    DetectionBox(
                        rect: BoxGeometry.viewRect(fromVisionRect: hand.normalizedRect, imageRect: imageRect),
                        label: hand.label,
                        isConfident: false
                    )
                }
                if let detection {
                    DetectionBox(
                        rect: BoxGeometry.viewRect(fromVisionRect: detection.normalizedRect, imageRect: imageRect),
                        label: detection.label
                    )
                }
            }
        }
        .clipped()
    }
}
