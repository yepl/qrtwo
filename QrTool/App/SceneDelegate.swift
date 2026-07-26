import SwiftUI
import UIKit

/// SwiftUI 的 App 生命周期底下其实还是 UIScene，
/// 但快捷方式的回调只在 UIWindowSceneDelegate 上，所以要挂一个。
///
/// 另外 iOS 27 起 UIScene 生命周期是**强制**的（Apple TN3187），
/// 老的 UIApplicationDelegate-only 启动路径会直接崩。
/// 用 SwiftUI App + 这套 delegate 桥接本来就是合规写法，不用额外改。
final class SceneDelegate: NSObject, UIWindowSceneDelegate {

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        // 冷启动：快捷方式在 connectionOptions 里，不走 performActionFor
        if let item = connectionOptions.shortcutItem {
            QuickActionRouter.shared.handle(item)
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        // 热启动（App 还在后台）走这里
        QuickActionRouter.shared.handle(shortcutItem)
        completionHandler(true)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        config.delegateClass = SceneDelegate.self
        return config
    }
}
