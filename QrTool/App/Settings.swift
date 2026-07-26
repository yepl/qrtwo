import Combine
import Foundation

/// 用户偏好。和 Android 版保持一致：**默认不自动读剪贴板**。
///
/// 注意这里没用 `@AppStorage` —— 它是 `DynamicProperty`，只在 View 里有效；
/// 放进 ObservableObject 不会触发 objectWillChange，改了界面不刷新。
/// 所以老老实实用 @Published + UserDefaults。
final class Settings: ObservableObject {

    static let shared = Settings()

    @Published var autoRead: Bool {
        didSet { defaults.set(autoRead, forKey: Keys.autoRead) }
    }

    @Published var introShown: Bool {
        didSet { defaults.set(introShown, forKey: Keys.introShown) }
    }

    private enum Keys {
        static let autoRead = "autoReadClipboard"
        static let introShown = "introShown"
    }

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.autoRead = defaults.bool(forKey: Keys.autoRead)
        self.introShown = defaults.bool(forKey: Keys.introShown)
    }
}
