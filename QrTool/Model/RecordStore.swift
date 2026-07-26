import Foundation
import SwiftUI

/// 极简持久层：一个 JSON 文件 + 原子写。
///
/// 和 Android 版的取舍一致 —— 那边没上 Room，这边也不上 SwiftData：
/// 就一种实体、几千条短文本，上 ORM 换来的是 schema 迁移和框架 bug 的风险，
/// 不划算。真存到十万条级别再换 SQLite/GRDB。
@MainActor
final class RecordStore: ObservableObject {

    static let shared = RecordStore()

    @Published private(set) var records: [QRRecord] = []

    /// 单条记录很小，但总量还是设个上限，免得无限增长
    private let maxRecords = 5000

    private let fileURL: URL
    /// 串行落盘，避免“新增后立刻编辑”时两次异步写入乱序覆盖。
    private let persistenceQueue = DispatchQueue(
        label: "com.qrtool.records.persist",
        qos: .utility
    )

    init(fileName: String = "records.json") {
        let dir = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory

        // Application Support 在沙盒里不一定已存在，得自己建
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent(fileName)
        load()
    }

    // MARK: - 查询

    func list(_ kind: RecordKind, query: String = "") -> [QRRecord] {
        let base = records.filter { $0.kind == kind }
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return base }
        return base.filter { $0.content.localizedCaseInsensitiveContains(query) }
    }

    func latest(_ kind: RecordKind) -> QRRecord? {
        records.first { $0.kind == kind }
    }

    func record(id: QRRecord.ID) -> QRRecord? {
        records.first { $0.id == id }
    }

    // MARK: - 增删

    @discardableResult
    func add(_ kind: RecordKind, content: String, format: String = "") -> QRRecord? {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let record = QRRecord(kind: kind, content: text, format: format)
        records.insert(record, at: 0)
        if records.count > maxRecords { records.removeLast(records.count - maxRecords) }
        persist()
        return record
    }

    /// 和该类型最新一条相同就跳过，避免反复点快捷方式刷屏
    func addIfChanged(_ kind: RecordKind, content: String, format: String = "") {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if latest(kind)?.content == text { return }
        add(kind, content: text, format: format)
    }

    func delete(_ record: QRRecord) {
        records.removeAll { $0.id == record.id }
        persist()
    }

    /// 修改原记录而不是新增一条，保留类型、格式和创建时间。
    @discardableResult
    func update(id: QRRecord.ID, content: String) -> Bool {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let index = records.firstIndex(where: { $0.id == id }) else { return false }
        guard records[index].content != text else { return true }
        records[index].content = text
        persist()
        return true
    }

    func clear(_ kind: RecordKind) {
        records.removeAll { $0.kind == kind }
        persist()
    }

    // MARK: - 读写

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let decoded = try? decoder.decode([QRRecord].self, from: data) else { return }
        records = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(records) else { return }
        let url = fileURL
        // 编码在主线程（几百 KB，很快），落盘扔到后台，别卡 UI
        persistenceQueue.async {
            // .atomic 保证要么写完整要么不动，中途被杀不会留半个损坏文件
            try? data.write(to: url, options: .atomic)
        }
    }
}
