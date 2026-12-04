import AVFoundation
import SwiftUI
import UIKit

/// A UIView whose backing layer is the camera preview layer.
final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer // safe: layerClass above guarantees the type
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        keepUpright()
    }

    /// Portrait-only app: make sure the preview is upright once the session has a connection.
    /// A camera switch creates a new connection, so `CameraPreview` calls this again then.
    func keepUpright() {
        if let connection = previewLayer.connection,
           connection.videoRotationAngle != 90,
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}

/// Converts Vision boxes into coordinates of the live preview.
@MainActor
final class PreviewGeometry {
    fileprivate weak var layer: AVCaptureVideoPreviewLayer?
    /// The camera currently shown, which decides the orientation to undo.
    fileprivate var position: AVCaptureDevice.Position = .front

    /// Vision rect → preview rect (in the preview view's own coordinates).
    func viewRect(for detection: Detection) -> CGRect? {
        guard let layer else { return nil }
        // 1. Flip y and undo the orientation we gave Vision → raw capture-device space.
        let deviceRect = BoxGeometry.metadataRect(
            fromVisionRect: detection.normalizedRect,
            orientation: CameraController.visionOrientation(for: position)
        )
        // 2. The preview layer knows its own rotation, mirroring and aspect-fill crop.
        let rect = layer.layerRectConverted(fromMetadataOutputRect: deviceRect)
        return rect.isNull || rect.isInfinite ? nil : rect
    }
}

/// SwiftUI wrapper around the preview layer.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let geometry: PreviewGeometry
    let position: AVCaptureDevice.Position

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill // fills the stage, crops the sides
        geometry.layer = view.previewLayer
        geometry.position = position
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        // Runs when the camera was switched: new connection, new orientation.
        geometry.position = position
        uiView.keepUpright()
    }
}
