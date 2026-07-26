import SwiftUI
import UIKit

/// 扫码结果弹窗。全文编辑、电话识别和后续动作都共享当前草稿。
struct ResultSheet: View {
    let record: QRRecord

    @EnvironmentObject private var store: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft: String
    @State private var savedContent: String
    @State private var copied = false
    @State private var saved = false

    init(record: QRRecord) {
        self.record = record
        _draft = State(initialValue: record.content)
        _savedContent = State(initialValue: record.content)
    }

    private var cleanDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var linkURL: URL? {
        let lower = cleanDraft.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return nil }
        return URL(string: cleanDraft)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        if !record.format.isEmpty {
                            Text(record.format).badgeChip()
                        }
                        Text("\(draft.utf8.count) B").badgeChip()
                        Spacer()
                    }

                    editableContent

                    Button {
                        saveChanges()
                    } label: {
                        Label(saved ? "已保存" : "保存修改",
                              systemImage: saved ? "checkmark" : "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButton(prominent: true)
                    .controlSize(.large)
                    .disabled(cleanDraft.isEmpty || draft == savedContent)

                    PhoneActionsView(content: draft)

                    VStack(spacing: 12) {
                        if let linkURL {
                            Button {
                                UIApplication.shared.open(linkURL)
                            } label: {
                                Label("打开链接", systemImage: "safari")
                                    .frame(maxWidth: .infinity)
                            }
                            .glassButton(prominent: true)
                        }

                        Button {
                            Pasteboard.write(draft)
                            copied = true
                        } label: {
                            Label(copied ? "已复制" : "复制内容",
                                  systemImage: copied ? "checkmark" : "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .glassButton()
                        .disabled(draft.isEmpty)

                        NavigationLink {
                            QRDetailView(text: draft)
                        } label: {
                            Label("生成二维码", systemImage: "qrcode")
                                .frame(maxWidth: .infinity)
                        }
                        .glassButton()
                        .disabled(cleanDraft.isEmpty)
                    }
                    .controlSize(.large)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("扫描结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("继续扫描") { dismiss() }
                }
            }
        }
        .onChange(of: draft) { _, newValue in
            copied = false
            if newValue != savedContent {
                saved = false
            }
        }
    }

    private var editableContent: some View {
        TextEditor(text: $draft)
            .font(.body)
            .frame(minHeight: 120)
            .scrollContentBackground(.hidden)
            .padding(12)
            .liquidGlass(cornerRadius: 18)
            .accessibilityLabel("扫描结果全文")
    }

    private func saveChanges() {
        let value = cleanDraft
        guard store.update(id: record.id, content: value) else { return }

        draft = value
        savedContent = value
        saved = true
        DynamicShortcuts.refresh(from: store.records)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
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
