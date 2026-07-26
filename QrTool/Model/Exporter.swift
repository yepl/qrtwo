import Foundation
import UIKit

enum ExportScope: String, CaseIterable, Identifiable {
    case scans
    case generated
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scans: return "仅扫码记录"
        case .generated: return "仅生成记录"
        case .all: return "全部记录"
        }
    }

    var systemImage: String {
        switch self {
        case .scans: return "qrcode.viewfinder"
        case .generated: return "qrcode"
        case .all: return "tray.full"
        }
    }

    fileprivate var fileToken: String { rawValue }

    func records(from records: [QRRecord]) -> [QRRecord] {
        switch self {
        case .scans: return records.filter { $0.kind == .scan }
        case .generated: return records.filter { $0.kind == .generate }
        case .all: return records
        }
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case text
    case csv
    case json
    case pdf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: return "TXT 纯文本"
        case .csv: return "CSV 表格"
        case .json: return "JSON 备份"
        case .pdf: return "PDF 二维码报告"
        }
    }

    var detail: String {
        switch self {
        case .text: return "便于粘贴到聊天或文档"
        case .csv: return "适合 Excel 和多维表格导入"
        case .json: return "保留完整结构化字段"
        case .pdf: return "包含每条文本及可扫描二维码"
        }
    }

    var systemImage: String {
        switch self {
        case .text: return "doc.plaintext"
        case .csv: return "tablecells"
        case .json: return "curlybraces"
        case .pdf: return "doc.richtext"
        }
    }

    fileprivate var fileExtension: String { rawValue == "text" ? "txt" : rawValue }
}

enum RecordExportError: LocalizedError {
    case noRecords
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .noRecords: return "所选范围没有可导出的记录。"
        case .encodingFailed: return "导出文件生成失败，请稍后重试。"
        }
    }
}

enum RecordExporter {

    static func writeTemp(
        _ records: [QRRecord],
        scope: ExportScope,
        format: ExportFormat
    ) throws -> URL {
        guard !records.isEmpty else { throw RecordExportError.noRecords }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            fileName(scope: scope, format: format)
        )
        let data: Data
        switch format {
        case .text:
            guard let encoded = buildText(records).data(using: .utf8) else {
                throw RecordExportError.encodingFailed
            }
            data = encoded
        case .csv:
            guard let encoded = buildCSV(records).data(using: .utf8) else {
                throw RecordExportError.encodingFailed
            }
            data = encoded
        case .json:
            data = try buildJSON(records)
        case .pdf:
            data = buildPDF(records)
        }

        try data.write(to: url, options: .atomic)
        return url
    }

    static func buildText(_ records: [QRRecord]) -> String {
        records.enumerated().map { index, record in
            "\(index + 1). \(kindName(record.kind)) · \(displayDate(record.createdAt))\n\(record.content)"
        }.joined(separator: "\n\n──────────\n\n")
    }

    static func buildCSV(_ records: [QRRecord]) -> String {
        var output = "\u{FEFF}type,content,format,time,epoch\r\n"
        for record in records {
            let fields = [
                record.kind == .scan ? "scan" : "generate",
                record.content,
                record.format,
                displayDate(record.createdAt),
                String(Int(record.createdAt.timeIntervalSince1970))
            ]
            output += fields.map(csvEscape).joined(separator: ",") + "\r\n"
        }
        return output
    }

    static func buildJSON(_ records: [QRRecord]) throws -> Data {
        let exportRecords = records.map {
            JSONRecord(
                id: $0.id.uuidString,
                type: $0.kind == .scan ? "scan" : "generate",
                content: $0.content,
                format: $0.format,
                createdAt: $0.createdAt,
                byteCount: $0.byteCount
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(exportRecords)
    }

    static func buildPDF(_ records: [QRRecord]) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "扫码工具二维码报告",
            kCGPDFContextCreator as String: "扫码工具"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: format)

        return renderer.pdfData { context in
            for (recordIndex, record) in records.enumerated() {
                drawPDFRecord(
                    record,
                    recordIndex: recordIndex,
                    totalRecords: records.count,
                    pageBounds: page,
                    context: context
                )
            }
        }
    }

    private static func drawPDFRecord(
        _ record: QRRecord,
        recordIndex: Int,
        totalRecords: Int,
        pageBounds: CGRect,
        context: UIGraphicsPDFRendererContext
    ) {
        let source = record.content as NSString
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 13),
            .foregroundColor: UIColor.black,
            .paragraphStyle: {
                let style = NSMutableParagraphStyle()
                style.lineSpacing = 4
                return style
            }()
        ]

        var location = 0
        var recordPage = 1
        repeat {
            context.beginPage()
            let isFirstPage = recordPage == 1
            drawPDFHeader(
                record,
                recordIndex: recordIndex,
                totalRecords: totalRecords,
                recordPage: recordPage,
                pageBounds: pageBounds
            )

            var textTop: CGFloat = 98
            if isFirstPage {
                if let qr = QRCodeGenerator.make(
                    record.content,
                    sizePoints: 210,
                    quietZoneModules: 4,
                    scale: 2
                ) {
                    let qrRect = CGRect(
                        x: (pageBounds.width - 210) / 2,
                        y: 92,
                        width: 210,
                        height: 210
                    )
                    UIColor.white.setFill()
                    UIBezierPath(roundedRect: qrRect.insetBy(dx: -8, dy: -8), cornerRadius: 8).fill()
                    qr.draw(in: qrRect)
                    textTop = 330
                } else {
                    let warning = "内容超过二维码容量，报告仅保留文本。"
                    warning.draw(
                        at: CGPoint(x: 40, y: 96),
                        withAttributes: [
                            .font: UIFont.systemFont(ofSize: 12),
                            .foregroundColor: UIColor.darkGray
                        ]
                    )
                    textTop = 124
                }
            }

            let textRect = CGRect(
                x: 40,
                y: textTop,
                width: pageBounds.width - 80,
                height: pageBounds.height - textTop - 48
            )

            if source.length > 0, location < source.length {
                let length = fittingLength(
                    source,
                    location: location,
                    size: textRect.size,
                    attributes: bodyAttributes
                )
                let range = source.rangeOfComposedCharacterSequences(
                    for: NSRange(location: location, length: length)
                )
                let chunk = source.substring(with: range)
                chunk.draw(
                    with: textRect,
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: bodyAttributes,
                    context: nil
                )
                location = NSMaxRange(range)
            }

            let footer = "扫码工具 · 记录 \(recordIndex + 1)/\(totalRecords) · 第 \(recordPage) 页"
            footer.draw(
                at: CGPoint(x: 40, y: pageBounds.height - 30),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 9),
                    .foregroundColor: UIColor.darkGray
                ]
            )
            recordPage += 1
        } while location < source.length
    }

    private static func drawPDFHeader(
        _ record: QRRecord,
        recordIndex: Int,
        totalRecords: Int,
        recordPage: Int,
        pageBounds: CGRect
    ) {
        let title = recordPage == 1 ? "二维码记录" : "二维码记录（续）"
        title.draw(
            at: CGPoint(x: 40, y: 30),
            withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 22),
                .foregroundColor: UIColor.black
            ]
        )

        let meta = "\(kindName(record.kind)) · \(displayDate(record.createdAt))"
            + (record.format.isEmpty ? "" : " · \(record.format)")
        meta.draw(
            at: CGPoint(x: 40, y: 62),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.darkGray
            ]
        )

        let counter = "\(recordIndex + 1) / \(totalRecords)"
        let size = counter.size(withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
        counter.draw(
            at: CGPoint(x: pageBounds.width - 40 - size.width, y: 38),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.darkGray
            ]
        )
    }

    private static func fittingLength(
        _ source: NSString,
        location: Int,
        size: CGSize,
        attributes: [NSAttributedString.Key: Any]
    ) -> Int {
        let remaining = source.length - location
        guard remaining > 0 else { return 0 }

        var low = 1
        var high = remaining
        var best = 0
        while low <= high {
            let midpoint = (low + high) / 2
            let range = source.rangeOfComposedCharacterSequences(
                for: NSRange(location: location, length: midpoint)
            )
            let candidate = source.substring(with: range)
            let bounds = candidate.boundingRect(
                with: CGSize(width: size.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )
            if ceil(bounds.height) <= size.height {
                best = range.length
                low = midpoint + 1
            } else {
                high = midpoint - 1
            }
        }

        if best > 0 { return best }
        return source.rangeOfComposedCharacterSequence(at: location).length
    }

    private static func csvEscape(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func fileName(scope: ExportScope, format: ExportFormat) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "qrtool-\(scope.fileToken)-\(formatter.string(from: Date())).\(format.fileExtension)"
    }

    private static func displayDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    private static func kindName(_ kind: RecordKind) -> String {
        kind == .scan ? "扫码记录" : "生成记录"
    }
}

private struct JSONRecord: Encodable {
    let id: String
    let type: String
    let content: String
    let format: String
    let createdAt: Date
    let byteCount: Int
}
