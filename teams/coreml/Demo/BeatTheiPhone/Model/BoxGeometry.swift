import CoreGraphics
import ImageIO

/// Turns Vision bounding boxes into screen rectangles. Pure functions, unit-tested.
///
/// Three coordinate spaces are involved:
/// 1. **Vision**: normalized 0…1, origin bottom-left, in the oriented image
///    (the image as Vision saw it after applying the `CGImagePropertyOrientation` we passed).
/// 2. **Top-left normalized**: the same box with the y axis flipped (UIKit convention).
/// 3. **Capture device ("metadata") space**: normalized 0…1, origin top-left, in the RAW
///    camera buffer before any rotation or mirroring. This is what
///    `AVCaptureVideoPreviewLayer.layerRectConverted(fromMetadataOutputRect:)` expects.
enum BoxGeometry {

    /// Vision (origin bottom-left) → top-left normalized: `y' = 1 - y - height`.
    static func topLeftRect(fromVisionRect rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.minY - rect.height, width: rect.width, height: rect.height)
    }

    /// Vision rect (in the oriented image) → capture device space (raw buffer), ready for
    /// `layerRectConverted(fromMetadataOutputRect:)`, which then applies the preview's
    /// rotation, mirroring and aspect-fill crop.
    ///
    /// We undo the orientation we gave Vision:
    /// - Front camera in portrait: `.leftMirrored` (EXIF 5), a *transpose*: x and y swap places.
    /// - Back camera in portrait: `.right` (EXIF 6), a 90° clockwise turn, which we turn back.
    /// If the box ends up in the wrong place on a device, the orientation is wrong:
    /// fix `CameraController.visionOrientation(for:)`, not this math.
    static func metadataRect(fromVisionRect rect: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        let r = topLeftRect(fromVisionRect: rect)
        switch orientation {
        case .up:
            return r
        case .leftMirrored:
            return CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width)
        case .right:
            return CGRect(x: r.minY, y: 1 - r.minX - r.width, width: r.height, height: r.width)
        default:
            // The app is portrait-only, so only `.leftMirrored` (front) and `.right` (back) are used.
            assertionFailure("Unsupported camera orientation \(orientation)")
            return r
        }
    }

    /// Intersection over union (IoU): how much two boxes overlap, from 0 (apart) to 1 (identical).
    /// The same measure Create ML uses to decide whether a detected box matches the real hand.
    static func intersectionOverUnion(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull else { return 0 }
        let overlap = intersection.width * intersection.height
        let union = a.width * a.height + b.width * b.height - overlap
        return union > 0 ? overlap / union : 0
    }

    /// Where an image of `imageSize` lands inside `bounds` with aspect-fit (`fill == false`)
    /// or aspect-fill (`fill == true`), centered. With fill the rect can stick out of `bounds`.
    static func displayedImageRect(imageSize: CGSize, in bounds: CGSize, fill: Bool) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scaleX = bounds.width / imageSize.width
        let scaleY = bounds.height / imageSize.height
        let scale = fill ? max(scaleX, scaleY) : min(scaleX, scaleY)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    /// Vision rect → view rect for a still image drawn in `imageRect` (from `displayedImageRect`).
    /// Used for photos and for the frozen camera frame, which are already upright.
    static func viewRect(fromVisionRect rect: CGRect, imageRect: CGRect) -> CGRect {
        let r = topLeftRect(fromVisionRect: rect)
        return CGRect(
            x: imageRect.minX + r.minX * imageRect.width,
            y: imageRect.minY + r.minY * imageRect.height,
            width: r.width * imageRect.width,
            height: r.height * imageRect.height
        )
    }
}
