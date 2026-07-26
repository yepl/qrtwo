import AVFoundation
import Combine
import UIKit

/// AVFoundation 扫码。用 `AVCaptureMetadataOutput` 而不是自己解图像 ——
/// 这是系统硬件加速的通路，比在 CPU 上跑 ZXing 省电得多，也更准。
///
/// 注意这个类**没有**标 `@MainActor`：会话的配置和启停必须在自己的串行队列上做
/// （`startRunning()` 是阻塞调用，放主线程会卡住 UI），而 `@Published` 又必须
/// 在主线程改。所以内部统一用 `publish {}` 把状态变更切回主线程。
final class CameraSession: NSObject, ObservableObject {

    enum Status: Equatable {
        case idle
        case running
        case denied
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var torchOn = false
    @Published private(set) var hasTorch = false

    /// 扫到结果的回调：(内容, 条码类型)。在主线程调用。
    var onFound: ((String, String) -> Void)?

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.qrtool.camera.session")
    private var device: AVCaptureDevice?
    private var configured = false

    /// 扫到一次后先停下来，等 UI 决定要不要继续。
    /// 只在主线程读写。
    private var accepting = true

    private func publish(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    // MARK: - 生命周期

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                if granted {
                    self.configureAndRun()
                } else {
                    self.publish { self.status = .denied }
                }
            }
        default:
            publish { self.status = .denied }
        }
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func resumeScanning() {
        publish { self.accepting = true }
    }

    private func configureAndRun() {
        sessionQueue.async { [weak self] in
            guard let self else { return }

            if !self.configured {
                switch self.buildSession() {
                case .success(let dev):
                    self.device = dev
                    self.configured = true
                    self.publish {
                        self.hasTorch = dev.hasTorch
                        self.accepting = true
                        self.status = .running
                    }
                case .failure(let message):
                    self.publish { self.status = .failed(message) }
                    return
                }
            } else {
                self.publish {
                    self.accepting = true
                    self.status = .running
                }
            }

            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    private enum BuildResult {
        case success(AVCaptureDevice)
        case failure(String)
    }

    /// 只在 sessionQueue 上调用
    private func buildSession() -> BuildResult {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .high

        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else {
            return .failure("找不到可用的后置摄像头")
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else {
            return .failure("无法添加条码识别输出")
        }
        session.addOutput(output)

        // ⚠️ 顺序不能反：metadataObjectTypes 必须在 addOutput **之后**设置，
        // 否则直接崩（"Cannot set metadataObjectTypes before adding output"）。
        // 而且只能设 availableMetadataObjectTypes 里有的，设了不支持的也会崩。
        output.setMetadataObjectsDelegate(self, queue: sessionQueue)
        let available = output.availableMetadataObjectTypes
        output.metadataObjectTypes = Self.supportedTypes.filter { available.contains($0) }

        if (try? dev.lockForConfiguration()) != nil {
            if dev.isFocusModeSupported(.continuousAutoFocus) {
                dev.focusMode = .continuousAutoFocus
            }
            // 让相机优先对近距离的码对焦，扫小码明显更快
            if dev.isAutoFocusRangeRestrictionSupported {
                dev.autoFocusRangeRestriction = .near
            }
            dev.unlockForConfiguration()
        }

        return .success(dev)
    }

    static let supportedTypes: [AVMetadataObject.ObjectType] = [
        .qr, .aztec, .dataMatrix, .pdf417,
        .ean13, .ean8, .upce,
        .code128, .code39, .code39Mod43, .code93,
        .itf14, .interleaved2of5
    ]

    // MARK: - 手电筒 / 变焦 / 对焦

    func toggleTorch() {
        guard let dev = device, dev.hasTorch else { return }
        sessionQueue.async { [weak self] in
            guard let self, (try? dev.lockForConfiguration()) != nil else { return }
            let next = !dev.isTorchActive
            dev.torchMode = next ? .on : .off
            dev.unlockForConfiguration()
            self.publish { self.torchOn = next }
        }
    }

    /// 双指缩放。**必须自己夹住范围** —— 超出上下限时直接抛 NSException，
    /// try? 是接不住的，会整个崩掉。
    func setZoom(_ factor: CGFloat) {
        guard let dev = device else { return }
        sessionQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            let upper = min(dev.maxAvailableVideoZoomFactor, 8)
            dev.videoZoomFactor = min(max(factor, dev.minAvailableVideoZoomFactor), upper)
            dev.unlockForConfiguration()
        }
    }

    var currentZoom: CGFloat { device?.videoZoomFactor ?? 1 }

    /// - Parameter point: 已经由 previewLayer 换算成设备坐标的点（0~1）
    func focus(at point: CGPoint) {
        guard let dev = device else { return }
        sessionQueue.async {
            guard (try? dev.lockForConfiguration()) != nil else { return }
            if dev.isFocusPointOfInterestSupported, dev.isFocusModeSupported(.autoFocus) {
                dev.focusPointOfInterest = point
                dev.focusMode = .autoFocus
            }
            if dev.isExposurePointOfInterestSupported,
               dev.isExposureModeSupported(.continuousAutoExposure) {
                dev.exposurePointOfInterest = point
                dev.exposureMode = .continuousAutoExposure
            }
            dev.unlockForConfiguration()
        }
    }
}

extension CameraSession: AVCaptureMetadataOutputObjectsDelegate {

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = obj.stringValue, !value.isEmpty else { return }
        let format = Self.displayName(for: obj.type)
        publish { [weak self] in
            guard let self, self.accepting else { return }
            self.accepting = false
            self.onFound?(value, format)
        }
    }

    static func displayName(for type: AVMetadataObject.ObjectType) -> String {
        switch type {
        case .qr: return "QR"
        case .aztec: return "Aztec"
        case .dataMatrix: return "DataMatrix"
        case .pdf417: return "PDF417"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upce: return "UPC-E"
        case .code128: return "Code128"
        case .code39, .code39Mod43: return "Code39"
        case .code93: return "Code93"
        case .itf14, .interleaved2of5: return "ITF"
        default: return type.rawValue
        }
    }
}
