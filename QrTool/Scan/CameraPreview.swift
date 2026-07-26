import AVFoundation
import SwiftUI
import UIKit

/// 把 AVCaptureVideoPreviewLayer 包成 SwiftUI 视图。
///
/// 关键在 `layerClass`：让 UIView 的 backing layer 直接就是预览层，
/// 这样不用手动同步 frame，旋转和布局都交给 UIKit 处理。
struct CameraPreview: UIViewRepresentable {

    let session: AVCaptureSession
    /// 点击对焦：回调里给的是已经换算好的设备坐标（0~1）
    var onTapToFocus: ((CGPoint) -> Void)?
    var onPinch: ((CGFloat) -> Void)?
    /// 捏合开始时要知道当前倍率，才能做相对缩放
    var currentZoomProvider: (() -> CGFloat)?

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator,
                                             action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        context.coordinator.view = view
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        weak var view: PreviewView?
        private var zoomAtGestureStart: CGFloat = 1

        init(_ parent: CameraPreview) { self.parent = parent }

        @objc func handleTap(_ gr: UITapGestureRecognizer) {
            guard let view else { return }
            let point = gr.location(in: view)
            // 别自己算坐标：预览是 resizeAspectFill，有裁剪和缩放，
            // 让 previewLayer 来换算成设备坐标
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: point)
            parent.onTapToFocus?(devicePoint)
        }

        @objc func handlePinch(_ gr: UIPinchGestureRecognizer) {
            switch gr.state {
            case .began:
                zoomAtGestureStart = parent.currentZoomProvider?() ?? 1
            case .changed:
                parent.onPinch?(zoomAtGestureStart * gr.scale)
            default:
                break
            }
        }
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // layerClass 已经保证了类型，这里强转是安全的
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
