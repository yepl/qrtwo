import SwiftUI
import UIKit

/// 二维码展示页。生成页与记录详情可直接编辑，临时预览保持只读。
struct QRDetailView: View {
    @Binding private var text: String
    private let isEditable: Bool
    private let onSave: ((String) -> Void)?

    @State private var savedText: String
    @State private var image: UIImage?
    @State private var errorMessage: String?
    @State private var shareItem: ShareItem?
    @State private var savedToast = false
    @Environment(\.displayScale) private var displayScale

    init(text: String) {
        _text = .constant(text)
        isEditable = false
        onSave = nil
        _savedText = State(initialValue: text)
    }

    init(text: Binding<String>, onSave: @escaping (String) -> Void) {
        _text = text
        isEditable = true
        self.onSave = onSave
        _savedText = State(initialValue: text.wrappedValue)
    }

    private var byteCount: Int { QRCodeGenerator.byteLength(text) }
    private var cleanText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                qrPreview
                contentBox

                if isEditable {
                    Button {
                        saveChanges()
                    } label: {
                        Label(savedToast ? "已保存" : "保存修改",
                              systemImage: savedToast ? "checkmark" : "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButton(prominent: true)
                    .controlSize(.large)
                    .disabled(
                        cleanText.isEmpty
                        || byteCount > QRCodeGenerator.maxBytes
                        || text == savedText
                    )
                }

                HStack(spacing: 12) {
                    Button {
                        Pasteboard.write(text)
                    } label: {
                        Label("复制全文", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButton()
                    .disabled(text.isEmpty)

                    Button {
                        share()
                    } label: {
                        Label("分享二维码", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButton()
                    .disabled(image == nil)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
        .navigationTitle("二维码")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: text) {
            savedToast = false
            render()
        }
        // 展示二维码时保持常亮，方便另一台设备扫码。
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    @ViewBuilder
    private var qrPreview: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .interpolation(.none)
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
    }

    private var contentBox: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if isEditable {
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: 140)
                    .scrollContentBackground(.hidden)
            } else {
                Text(text)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("\(byteCount) / \(QRCodeGenerator.maxBytes) 字节")
                .font(.caption.monospaced())
                .foregroundStyle(byteCount > QRCodeGenerator.maxBytes ? .red : .secondary)
        }
        .padding(14)
        .liquidGlass(cornerRadius: 16)
    }

    private func saveChanges() {
        let value = cleanText
        guard !value.isEmpty, QRCodeGenerator.byteLength(value) <= QRCodeGenerator.maxBytes else {
            return
        }
        text = value
        onSave?(value)
        savedText = value
        savedToast = true
    }

    private func render() {
        guard !cleanText.isEmpty else {
            errorMessage = "请输入内容"
            image = nil
            return
        }
        guard byteCount <= QRCodeGenerator.maxBytes else {
            errorMessage = "内容过长（\(byteCount) B），二维码最多约 \(QRCodeGenerator.maxBytes) 字节"
            image = nil
            return
        }
        errorMessage = nil
        image = QRCodeGenerator.make(
            text,
            sizePoints: 300,
            quietZoneModules: 1,
            scale: displayScale
        )
    }

    /// 分享图片使用标准的四模块静区，保存到相册后仍容易识别。
    private func share() {
        guard let export = QRCodeGenerator.make(
            text,
            sizePoints: 512,
            quietZoneModules: 4,
            scale: 2
        ), let data = export.pngData() else { return }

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

/// 系统分享面板会自动展示“文件”、AirDrop、信息和已安装 App 的分享扩展。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
