import Combine
import UIKit

enum QuickAction: Equatable {
    case scan
    case generate
    /// 动态快捷方式：最近扫到的内容，点一下直接生成二维码
    case recent(String)

    static let scanType = "com.qrtool.action.scan"
    static let generateType = "com.qrtool.action.generate"
    static let recentPrefix = "com.qrtool.action.recent."
    static let payloadKey = "content"

    init?(_ item: UIApplicationShortcutItem) {
        switch item.type {
        case Self.scanType:
            self = .scan
        case Self.generateType:
            self = .generate
        default:
            guard item.type.hasPrefix(Self.recentPrefix),
                  let text = item.userInfo?[Self.payloadKey] as? String,
                  !text.isEmpty else { return nil }
            self = .recent(text)
        }
    }
}

/// 长按图标 → 快捷方式点击后，事件先到 SceneDelegate，
/// 再通过这个单例传给 SwiftUI 视图层。
final class QuickActionRouter: ObservableObject {
    static let shared = QuickActionRouter()
    @Published var pending: QuickAction?

    private init() {}

    func handle(_ item: UIApplicationShortcutItem) {
        guard let action = QuickAction(item) else { return }
        if Thread.isMainThread {
            pending = action
        } else {
            DispatchQueue.main.async { self.pending = action }
        }
    }
}

/// 动态快捷方式：把最近扫到的内容顶进长按菜单。
///
/// iOS 和 Android 的槽位规则不同：iOS 长按最多显示 4 个，
/// 静态的（Info.plist 里那两个）排在前面，动态的接在后面。
/// 这里放 2 个，正好凑满且不会把静态的挤掉。
enum DynamicShortcuts {

    static let maxItems = 2

    static func refresh(from records: [QRRecord]) {
        let recent = records.filter { $0.kind == .scan }.prefix(maxItems)
        let items: [UIApplicationShortcutItem] = recent.enumerated().map { index, record in
            let label = record.content
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespaces)
            return UIApplicationShortcutItem(
                type: QuickAction.recentPrefix + String(index),
                localizedTitle: String(label.prefix(20)),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "qrcode"),
                // userInfo 的值必须符合 NSSecureCoding，String 可以直接放
                userInfo: [QuickAction.payloadKey: label as NSString]
            )
        }
        DispatchQueue.main.async {
            UIApplication.shared.shortcutItems = items
        }
    }
}
