import Foundation

enum CSVExporter {

    /// 按 RFC 4180 转义：含逗号 / 引号 / 换行的字段整体加双引号，
    /// 字段内的引号写成两个。扫码结果里出现逗号和换行很常见
    /// （vCard、WiFi 配置码都会），不转义导出的表格就是错的。
    private static func escape(_ s: String) -> String {
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    static func build(_ records: [QRRecord]) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"

        var out = ""
        // BOM：不写的话 Excel 会按本地编码解，中文全是乱码
        out.append("\u{FEFF}")
        out.append("type,content,format,time,epoch\r\n")
        for r in records {
            out.append(r.kind == .scan ? "scan" : "generate")
            out.append(",")
            out.append(escape(r.content))
            out.append(",")
            out.append(escape(r.format))
            out.append(",")
            out.append(fmt.string(from: r.createdAt))
            out.append(",")
            out.append(String(Int(r.createdAt.timeIntervalSince1970)))
            out.append("\r\n")
        }
        return out
    }

    static func fileName() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyyMMdd-HHmmss"
        return "qrtool-\(fmt.string(from: Date())).csv"
    }

    /// 写到临时目录，返回可以交给分享面板的 URL
    static func writeTemp(_ records: [QRRecord]) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName())
        guard let data = build(records).data(using: .utf8) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
