import SwiftUI
import UIKit

/// 二维码展示页：负责画码 + 保存 / 分享
struct QRDetailView: View {

    let text: String

    @State private var image: UIImage?
    @State private var errorMessage: String?
    @State private var shareItem: ShareItem?
    @State private var savedToast = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let image {
                    // 强制白底：深色模式下二维码没有白底是扫不出来的
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.none)          // 关掉插值，放大不糊
                        .scaledToFit()
                        .frame(maxWidth: 300)
                        .padding(14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
                } else if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(24)
                }

                Text(text)
                    .font(.footnote)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .liquidGlass(cornerRadius: 16)

                HStack(spacing: 12) {
                    Button {
                        Pasteboard.write(text)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                    }
                    .glassButton()

                    Button {
                        share()
                    } label: {
                        Label("分享", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .glassButton()
                }
                .controlSize(.large)
                .disabled(image == nil)
            }
            .padding(20)
        }
        .navigationTitle("二维码")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: text) { render() }
        // 展示二维码时保持常亮，方便别人慢慢扫
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func render() {
        let bytes = QRCodeGenerator.byteLength(text)
        guard bytes <= QRCodeGenerator.maxBytes else {
            errorMessage = "内容过长（\(bytes) B），二维码最多约 \(QRCodeGenerator.maxBytes) 字节"
            image = nil
            return
        }
        errorMessage = nil
        image = QRCodeGenerator.make(text, sizePoints: 300, quietZoneModules: 1, scale: displayScale)
    }

    /// 分享用的图要重新生成：静区给标准的 4 个模块，
    /// 不然别人保存到相册后再扫很容易失败
    private func share() {
        guard let export = QRCodeGenerator.make(text, sizePoints: 512, quietZoneModules: 4, scale: 2),
              let data = export.pngData() else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("qr-\(Int(Date().timeIntervalSince1970)).png")
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        shareItem = ShareItem(url: url)
    }
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// UIActivityViewController 的 SwiftUI 包装。
/// 系统分享面板里自带「存储图像」，所以不用单独写存相册的代码，
/// 也就免掉了 NSPhotoLibraryAddUsageDescription 之外的权限处理。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
