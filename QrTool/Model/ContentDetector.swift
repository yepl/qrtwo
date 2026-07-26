import Foundation

struct DetectedPhone: Identifiable, Hashable {
    let displayNumber: String
    let dialableNumber: String
    let suggestedName: String?

    var id: String { dialableNumber }
}

enum ContentDetector {

    static func phones(in content: String) -> [DetectedPhone] {
        guard !content.isEmpty else { return [] }

        let source = content as NSString
        var matches: [(range: NSRange, value: String)] = []

        if let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
        ) {
            let fullRange = NSRange(location: 0, length: source.length)
            detector.enumerateMatches(in: content, options: [], range: fullRange) { result, _, _ in
                guard let result, let number = result.phoneNumber else { return }
                matches.append((result.range, number))
            }
        }

        // NSDataDetector 会因地区和文本上下文漏掉部分号码，补充常见手机号及
        // 带空格、短横线的 7～15 位候选。这里只发现候选，不验证号码真实性。
        let patterns = [
            #"(?<!\d)(?:\+?86[\s-]?)?1[3-9]\d{9}(?!\d)"#,
            #"(?<!\d)\+?\d(?:[\s-]?\d){6,14}(?!\d)"#
        ]
        let fullRange = NSRange(location: 0, length: source.length)
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            expression.enumerateMatches(in: content, options: [], range: fullRange) { result, _, _ in
                guard let result else { return }
                matches.append((result.range, source.substring(with: result.range)))
            }
        }

        var seen = Set<String>()
        return matches
            .sorted { $0.range.location < $1.range.location }
            .compactMap { match in
                let dialable = normalizedPhone(match.value)
                let digits = dialable.filter(\.isNumber)
                guard (7...15).contains(digits.count), seen.insert(digits).inserted else {
                    return nil
                }
                return DetectedPhone(
                    displayNumber: match.value.trimmingCharacters(in: .whitespacesAndNewlines),
                    dialableNumber: dialable,
                    suggestedName: suggestedName(in: source, before: match.range)
                )
            }
    }

    private static func normalizedPhone(_ value: String) -> String {
        let hasLeadingPlus = value.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("+")
        let digits = value.filter(\.isNumber)
        return hasLeadingPlus ? "+" + digits : digits
    }

    private static func suggestedName(in source: NSString, before phoneRange: NSRange) -> String? {
        let lineRange = source.lineRange(for: phoneRange)
        let prefixLength = max(0, phoneRange.location - lineRange.location)
        guard prefixLength > 0 else { return nil }

        let prefix = source.substring(
            with: NSRange(location: lineRange.location, length: prefixLength)
        )
        let separators = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: ":：,，;；-|"))
        let candidate = prefix.trimmingCharacters(in: separators)
        guard !candidate.isEmpty, candidate.count <= 30 else { return nil }
        return candidate
    }
}
