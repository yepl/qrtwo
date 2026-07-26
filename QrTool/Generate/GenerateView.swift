import SwiftUI
import UIKit

struct GenerateView: View {

    @EnvironmentObject private var store: RecordStore
    @EnvironmentObject private var settings: Settings

    @State private var text = ""
    @State private var clipState: PasteboardState = .empty
    @State private var showEditor = false
    @State private var draft = ""
    /// 从快捷方式进来时带的内容
    var initialText: String?

    var body: some View {
        NavigationStack {
            Group {
                if text.isEmpty {
                    emptyState
                } else {
                    QRDetailView(text: $text) { value in
                        store.addIfChanged(.generate, content: value)
                    }
                        .toolbar { toolbarItems }
                }
            }
            .navigationTitle("生成二维码")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear(perform: prepare)
        // 从别的 App 切回来时剪贴板可能变了，重新 peek 一次（不会弹窗）
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification
        )) { _ in
            clipState = Pasteboard.peek()
        }
        .sheet(isPresented: $showEditor) { editor }
    }

    // MARK: - 空态

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "qrcode")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text(clipState.hint)
                .font(.headline)

            Button {
                readClipboard()
            } label: {
                Label("读取剪贴板", systemImage: "doc.on.clipboard")
                    .padding(.horizontal, 12)
            }
            .glassButton(prominent: true)
            .controlSize(.large)
            .disabled(clipState != .text)

            Button("手动输入") {
                draft = ""
                showEditor = true
            }
            .glassButton()

            Text("点「读取剪贴板」后系统可能弹一次「允许粘贴」。这是 iOS 16 起的隐私机制，"
                 + "没有权限或 API 可以关闭；读取本 App 自己复制的内容不会弹。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.top, 8)
        }
        .padding(24)
    }

    // MARK: - 编辑器

    private var editor: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $draft)
                    .font(.body)
                    .frame(minHeight: 180)
                    .padding(8)
                    .liquidGlass(cornerRadius: 16)
                    .padding(16)

                Text("\(QRCodeGenerator.byteLength(draft)) / \(QRCodeGenerator.maxBytes) 字节")
                    .font(.caption.monospaced())
                    .foregroundStyle(
                        QRCodeGenerator.byteLength(draft) > QRCodeGenerator.maxBytes ? .red : .secondary
                    )
                Spacer()
            }
            .navigationTitle("输入内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showEditor = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("生成") {
                        showEditor = false
                        apply(draft, save: true)
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    readClipboard()
                } label: {
                    Label("重新读取剪贴板", systemImage: "doc.on.clipboard")
                }
                Button {
                    draft = text
                    showEditor = true
                } label: {
                    Label("编辑内容", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    text = ""
                    clipState = Pasteboard.peek()
                } label: {
                    Label("清空", systemImage: "xmark")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    // MARK: - 行为

    private func prepare() {
        clipState = Pasteboard.peek()

        if let initialText, !initialText.isEmpty {
            apply(initialText, save: false)
            return
        }
        // 只有用户在设置里主动开了自动读取，才在这里真读
        if settings.autoRead, clipState == .text {
            readClipboard()
        }
    }

    private func readClipboard() {
        let value = Pasteboard.readText()
        guard !value.isEmpty else {
            clipState = Pasteboard.peek()
            return
        }
        apply(value, save: true)
    }

    private func apply(_ value: String, save: Bool) {
        text = value
        if save {
            store.addIfChanged(.generate, content: value)
        }
    }
}
