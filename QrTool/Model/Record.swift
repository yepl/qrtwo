import Foundation

enum RecordKind: Int, Codable, CaseIterable, Identifiable, Hashable {
    case scan = 0
    case generate = 1

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .scan: return "扫码记录"
        case .generate: return "生成记录"
        }
    }

    var emptyHint: String {
        switch self {
        case .scan: return "还没有扫码记录\n去「扫一扫」页面扫一个"
        case .generate: return "还没有生成记录\n去「生成」页面读一次剪贴板"
        }
    }
}

struct QRRecord: Identifiable, Codable, Hashable {
    let id: UUID
    var kind: RecordKind
    var content: String
    /// 条码类型，例如 QR / EAN-13；生成的记录留空
    var format: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        kind: RecordKind,
        content: String,
        format: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.content = content
        self.format = format
        self.createdAt = createdAt
    }

    var isURL: Bool {
        let lower = content.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    var byteCount: Int { content.utf8.count }
}
