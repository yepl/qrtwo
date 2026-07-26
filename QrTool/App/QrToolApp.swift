import SwiftUI

@main
struct QrToolApp: App {

    // 桥接到 UIKit：快捷方式的回调只在 UIWindowSceneDelegate 上
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var store = RecordStore.shared
    @StateObject private var settings = Settings.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(settings)
        }
    }
}
