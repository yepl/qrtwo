import SwiftUI
import UIKit

/// 统一的复制按钮：短暂显示成功状态并自动恢复，连续点击会重置计时。
struct CopyFeedbackButton: View {
    let text: String
    var title: String = "复制全文"
    var copiedTitle: String = "已复制"

    @State private var copied = false
    @State private var feedbackSequence = 0

    var body: some View {
        Button {
            copy()
        } label: {
            Label(
                copied ? copiedTitle : title,
                systemImage: copied ? "checkmark" : "doc.on.doc"
            )
            .frame(maxWidth: .infinity)
        }
        .glassButton()
        .disabled(text.isEmpty)
        .accessibilityLabel(copied ? copiedTitle : title)
    }

    private func copy() {
        Pasteboard.write(text)
        feedbackSequence += 1
        let sequence = feedbackSequence

        withAnimation(.easeInOut(duration: 0.15)) {
            copied = true
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: copiedTitle)

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard feedbackSequence == sequence else { return }
            withAnimation(.easeInOut(duration: 0.15)) {
                copied = false
            }
        }
    }
}
