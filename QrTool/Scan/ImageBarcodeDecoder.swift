import CoreImage
import ImageIO
import UIKit
import Vision

/// 从相册图片里识别条码。
///
/// 用 Vision 而不是自己搞 ZXing —— 系统框架，识别率好，还免费拿到多码检测。
/// 相册图和相机帧的区别是"只有一次机会"，所以顺带试一次反色，
/// 兼容深色背景上的白色码。
enum ImageBarcodeDecoder {

    static func decode(_ image: UIImage) -> (content: String, format: String)? {
        guard let cg = image.cgImage else { return nil }
        let orientation = cgOrientation(image.imageOrientation)

        if let hit = run(cg, orientation: orientation) { return hit }

        // 反色再试一次
        if let inverted = invert(cg), let hit = run(inverted, orientation: orientation) {
            return hit
        }
        return nil
    }

    private static func run(_ cg: CGImage, orientation: CGImagePropertyOrientation)
        -> (content: String, format: String)? {
        let request = VNDetectBarcodesRequest()
        // 不限制 symbologies，Vision 默认就把支持的都试一遍
        let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let obs = request.results?.first(where: { ($0.payloadStringValue ?? "").isEmpty == false }),
              let payload = obs.payloadStringValue else { return nil }
        return (payload, displayName(obs.symbology))
    }

    private static func invert(_ cg: CGImage) -> CGImage? {
        let ci = CIImage(cgImage: cg)
        guard let filter = CIFilter(name: "CIColorInvert") else { return nil }
        filter.setValue(ci, forKey: kCIInputImageKey)
        guard let out = filter.outputImage else { return nil }
        return CIContext(options: nil).createCGImage(out, from: out.extent)
    }

    /// UIImage.Orientation 和 CGImagePropertyOrientation 的取值**不是**一一对应的，
    /// 不能直接用 rawValue 转，必须显式映射。
    private static func cgOrientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    private static func displayName(_ s: VNBarcodeSymbology) -> String {
        switch s {
        case .qr: return "QR"
        case .aztec: return "Aztec"
        case .dataMatrix: return "DataMatrix"
        case .pdf417: return "PDF417"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upce: return "UPC-E"
        case .code128: return "Code128"
        case .code39, .code39Checksum: return "Code39"
        case .code93, .code93i: return "Code93"
        case .itf14, .i2of5, .i2of5Checksum: return "ITF"
        default: return s.rawValue
        }
    }
}
