import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum QRCodeGenerator {

    /// QR 版本 40、纠错等级 M 时的字节模式容量上限。
    /// （L=2953 / M=2331 / Q=1663 / H=1273）
    /// 中文按 UTF-8 算 3 字节，所以纯中文最多约 777 字。
    static let maxBytes = 2331

    static func byteLength(_ text: String) -> Int { text.utf8.count }

    /// - Parameters:
    ///   - sizePoints: 期望边长（点）
    ///   - quietZoneModules: 静区宽度，单位是**模块数**。
    ///     CIQRCodeGenerator 自带 1 个模块的静区，屏幕显示够用；
    ///     导出图片建议给到 4（标准静区），否则别人从相册里扫容易失败。
    static func make(
        _ text: String,
        sizePoints: CGFloat,
        quietZoneModules: Int = 1,
        scale: CGFloat = UIScreen.main.scale
    ) -> UIImage? {
        guard !text.isEmpty, let data = text.data(using: .utf8) else { return nil }
        guard data.count <= maxBytes else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }

        // output.extent 的边长 = 模块数（含自带的 1 模块静区）
        let modules = output.extent.width
        let targetPixels = sizePoints * scale
        // 取整数倍放大，保证每个模块都是整像素，边缘不会糊
        let factor = max(1, floor(targetPixels / modules))

        // samplingNearest 关掉插值平滑；不加这句放大后边缘会是灰的
        let scaled = output
            .samplingNearest()
            .transformed(by: CGAffineTransform(scaleX: factor, y: factor))

        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }

        let extra = CGFloat(max(0, quietZoneModules - 1)) * factor
        if extra <= 0 {
            return UIImage(cgImage: cgImage, scale: scale, orientation: .up)
        }
        return padded(cgImage, by: extra, scale: scale)
    }

    /// 在四周补白边，把静区从 1 个模块加到需要的宽度
    private static func padded(_ cgImage: CGImage, by inset: CGFloat, scale: CGFloat) -> UIImage? {
        let side = CGFloat(cgImage.width) + inset * 2
        let size = CGSize(width: side, height: side)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1          // 这里按像素画，最后再套 scale
        format.opaque = true

        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let rect = CGRect(x: inset, y: inset,
                              width: CGFloat(cgImage.width), height: CGFloat(cgImage.height))
            // UIKit 的 y 轴朝下，CGImage 朝上，直接 draw(_:in:) 会上下翻转，
            // 用 UIImage 包一层再画就不会
            UIImage(cgImage: cgImage).draw(in: rect)
        }
        guard let cg = image.cgImage else { return image }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }
}
