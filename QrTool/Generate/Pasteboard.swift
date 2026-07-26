import UIKit

enum PasteboardState {
    case empty
    case nonText
    case text

    var hint: String {
        switch self {
        case .text: return "剪贴板里有文本内容"
        case .nonText: return "剪贴板里不是文本（图片 / 文件等）"
        case .empty: return "剪贴板为空"
        }
    }
}

enum Pasteboard {

    /// 只查元数据，**不会**触发系统的「允许粘贴」弹窗。
    ///
    /// `hasStrings` 和 Android 的 `getPrimaryClipDescription()` 是同一个思路：
    /// 先看剪贴板里是不是文本，再决定要不要真读。
    static func peek() -> PasteboardState {
        let pb = UIPasteboard.general
        if pb.hasStrings || pb.hasURLs { return .text }
        if pb.hasImages || pb.hasColors { return .nonText }
        return .empty
    }

    /// 真正读取内容。
    ///
    /// ⚠️ iOS 16 起，读取**其他应用**放进来的内容会弹一次「允许粘贴」。
    /// 读自己写进去的不弹。没有权限或 API 能关掉这个弹窗——
    /// 唯一的零弹窗方案是用 `UIPasteControl`（见 README「后续可做」）。
    ///
    /// 所以这个函数只应该由用户的明确操作（点按钮）触发。
    static func readText() -> String {
        let pb = UIPasteboard.general
        if let s = pb.string {
            return s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let url = pb.url {
            return url.absoluteString
        }
        return ""
    }

    static func write(_ text: String) {
        UIPasteboard.general.string = text
    }
}
