import SwiftUI
import UIKit

/// 扫码结果弹窗
struct ResultSheet: View {

    let record: QRRecord
    var onDismiss: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        if !record.format.isEmpty {
                            Text(record.format).badgeChip()
                        }
                        Text("\(record.byteCount) B").badgeChip()
                        Spacer()
                    }

                    Text(record.content)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .liquidGlass(cornerRadius: 18)

                    PhoneActionsView(content: record.content)

                    VStack(spacing: 12) {
                        if record.isURL {
                            Button {
                                if let url = URL(string: record.content) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("打开链接", systemImage: "safari")
                                    .frame(maxWidth: .infinity)
                            }
                            .glassButton(prominent: true)
                        }

                        Button {
                            Pasteboard.write(record.content)
                            copied = true
                        } label: {
                            Label(copied ? "已复制" : "复制内容",
                                  systemImage: copied ? "checkmark" : "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .glassButton()

                        NavigationLink {
                            QRDetailView(text: record.content)
                        } label: {
                            Label("生成二维码", systemImage: "qrcode")
                                .frame(maxWidth: .infinity)
                        }
                        .glassButton()
                    }
                    .controlSize(.large)
                }
                .padding(20)
            }
            .navigationTitle("扫描结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("继续扫描") {
                        onDismiss()
                        dismiss()
                    }
                }
            }
        }
    }
}

extension View {
    func badgeChip() -> some View {
        self
            .font(.caption.monospaced())
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .liquidGlass(cornerRadius: 10)
    }
}
