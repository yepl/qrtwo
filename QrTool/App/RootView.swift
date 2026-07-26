import SwiftUI

struct RootView: View {

    @EnvironmentObject private var store: RecordStore
    @EnvironmentObject private var settings: Settings
    @StateObject private var router = QuickActionRouter.shared

    @State private var tab: Tab = .scan
    /// 从「最近扫到的」动态快捷方式带进来的内容
    @State private var pendingText: String?
    @State private var showIntro = false

    enum Tab: Hashable { case scan, generate, history }

    var body: some View {
        TabView(selection: $tab) {
            ScanView()
                .tabItem { Label("扫一扫", systemImage: "qrcode.viewfinder") }
                .tag(Tab.scan)

            // id 让快捷方式带内容进来时能强制重建，重新走 prepare()
            GenerateView(initialText: pendingText)
                .id(pendingText ?? "")
                .tabItem { Label("生成", systemImage: "qrcode") }
                .tag(Tab.generate)

            HistoryView()
                .tabItem { Label("记录", systemImage: "clock") }
                .tag(Tab.history)
        }
        .onAppear {
            if !settings.introShown { showIntro = true }
            DynamicShortcuts.refresh(from: store.records)
            consumePendingAction()
        }
        .onChange(of: router.pending) { _, _ in
            consumePendingAction()
        }
        .sheet(isPresented: $showIntro) {
            IntroSheet(onDone: { settings.introShown = true })
        }
    }

    /// 冷启动时 Quick Action 会早于 RootView 到达，必须在首次出现时主动消费。
    /// 热启动仍由 onChange 触发；处理后清空可避免视图重建时重复执行。
    private func consumePendingAction() {
        guard let action = router.pending else { return }
        handle(action)
        router.pending = nil
    }

    private func handle(_ action: QuickAction) {
        switch action {
        case .scan:
            pendingText = nil
            tab = .scan
        case .generate:
            pendingText = nil
            tab = .generate
        case .recent(let text):
            pendingText = text
            tab = .generate
        }
    }
}

/// 首启说明。**不是**权限申请 —— iOS 根本没有可申请的剪贴板权限，
/// 这里只是把规则讲清楚，免得用户之后看到「允许粘贴」以为在偷读。
struct IntroSheet: View {

    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("关于剪贴板读取").font(.title2.bold())

                    Text("iOS 没有可以提前申请的「剪贴板权限」，系统的规则是这样的：")

                    bullet("只有 App 在前台时才能访问剪贴板。")
                    bullet("iOS 16 起，读取其他 App 放进来的内容会弹一次「允许粘贴」。"
                           + "读取本 App 自己复制的内容不弹。")
                    bullet("只查「剪贴板里是不是文本」不会弹窗，本 App 进页面时只做这一步。")

                    Text("所以默认不自动读取：进「生成」页后由你点一次按钮再读。"
                         + "想一步到位可以打开下面的开关。")

                    Toggle("打开 App 时自动读取剪贴板", isOn: $settings.autoRead)
                        .padding(.top, 8)
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("知道了") {
                        onDone()
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
            Text(text)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
