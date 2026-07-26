import SwiftUI

struct ExportView: View {
    @EnvironmentObject private var store: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var scope: ExportScope
    @State private var format: ExportFormat = .pdf
    @State private var shareItem: ShareItem?
    @State private var errorMessage: String?

    init(defaultScope: ExportScope = .all) {
        _scope = State(initialValue: defaultScope)
    }

    private var selectedRecords: [QRRecord] { scope.records(from: store.records) }

    var body: some View {
        NavigationStack {
            Form {
                Section("导出范围") {
                    Picker("导出范围", selection: $scope) {
                        ForEach(ExportScope.allCases) { option in
                            Label(option.title, systemImage: option.systemImage).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("文件格式") {
                    Picker("文件格式", selection: $format) {
                        ForEach(ExportFormat.allCases) { option in
                            VStack(alignment: .leading) {
                                Label(option.title, systemImage: option.systemImage)
                                Text(option.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section {
                    LabeledContent("将导出", value: "\(selectedRecords.count) 条记录")
                    if format == .csv {
                        Text("CSV 保存文本字段，不包含图片；需要二维码图片请选择 PDF。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if format == .pdf {
                        Text("PDF 会为每条记录附上带标准静区的二维码和原始文本。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        exportAndShare()
                    } label: {
                        Label("生成文件并分享", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(selectedRecords.isEmpty)
                } footer: {
                    Text("分享面板会显示“文件”、AirDrop、邮件、信息，以及设备上已启用分享扩展的飞书等应用。")
                }
            }
            .navigationTitle("导出记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .alert(
                "导出失败",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "未知错误")
            }
        }
    }

    private func exportAndShare() {
        do {
            let url = try RecordExporter.writeTemp(
                selectedRecords,
                scope: scope,
                format: format
            )
            shareItem = ShareItem(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
