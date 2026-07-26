import SwiftUI

struct HistoryView: View {

    @EnvironmentObject private var store: RecordStore

    @State private var kind: RecordKind = .scan
    @State private var query = ""
    @State private var exportURL: URL?
    @State private var showClearConfirm = false

    private var items: [QRRecord] { store.list(kind, query: query) }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView(
                        query.isEmpty ? "暂无记录" : "没有匹配的记录",
                        systemImage: query.isEmpty ? "tray" : "magnifyingglass",
                        description: Text(query.isEmpty ? kind.emptyHint : "换个关键字试试")
                    )
                } else {
                    list
                }
            }
            .navigationTitle("记录")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, prompt: "搜索记录内容")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("类型", selection: $kind) {
                        ForEach(RecordKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 220)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            export()
                        } label: {
                            Label("导出 CSV", systemImage: "square.and.arrow.up")
                        }
                        .disabled(items.isEmpty)

                        Button(role: .destructive) {
                            showClearConfirm = true
                        } label: {
                            Label("清空「\(kind.title)」", systemImage: "trash")
                        }
                        .disabled(store.list(kind).isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog(
                "确定清空「\(kind.title)」的全部记录？此操作不可撤销。",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("清空", role: .destructive) {
                    store.clear(kind)
                    DynamicShortcuts.refresh(from: store.records)
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(item: Binding(
                get: { exportURL.map { ShareItem(url: $0) } },
                set: { if $0 == nil { exportURL = nil } }
            )) { item in
                ShareSheet(items: [item.url])
            }
        }
    }

    private var list: some View {
        List {
            ForEach(items) { record in
                NavigationLink {
                    QRDetailView(text: record.content)
                } label: {
                    row(record)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        store.delete(record)
                        DynamicShortcuts.refresh(from: store.records)
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading) {
                    Button {
                        Pasteboard.write(record.content)
                    } label: {
                        Label("复制", systemImage: "doc.on.doc")
                    }
                    .tint(.blue)
                }
            }
        }
        .listStyle(.plain)
    }

    private func row(_ record: QRRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(record.content)
                .lineLimit(3)
                .font(.body)
            HStack(spacing: 8) {
                Text(record.createdAt, format: .dateTime.month().day().hour().minute().second())
                if !record.format.isEmpty {
                    Text("·")
                    Text(record.format)
                }
                Text("·")
                Text("\(record.byteCount) B")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func export() {
        exportURL = CSVExporter.writeTemp(items)
    }
}
