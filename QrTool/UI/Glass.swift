import SwiftUI

// ============================================================================
//  这是整个工程里**唯一**调用 iOS 26 Liquid Glass API 的文件。
//
//  为什么要集中：`.glassEffect()` / `GlassEffectContainer` / `.buttonStyle(.glass)`
//  只存在于 iOS 26 及更新的 SDK 里。如果用 Xcode 25 或更早的版本编译，
//  这些符号根本不存在，`if #available` 也救不了（那是运行期检查，
//  编译期照样找不到符号）。所以要用**编译期**开关把它们围起来。
//
//  `#if compiler(>=6.2)` 就是这个开关：Xcode 26 带的是 Swift 6.2，
//  Xcode 27 带的更高。用编译器版本代理 SDK 版本是社区通行做法。
//
//  运行期再用 `if #available(iOS 26.0, *)` 兜一层，
//  这样同一个包在 iOS 17~25 上会自动退回 `.ultraThinMaterial`。
//
//  关于 iOS 27：WWDC 2026 上 Liquid Glass 做了第二轮打磨（新增系统级
//  「玻璃强度」滑块、对比度修正）。对开发者来说**不需要改代码**——
//  用新 SDK 重新编译就会自动拿到新外观，`.glassEffect()` 的调用方式没变。
//  另外 Xcode 27 移除了 `UIDesignRequiresCompatibility` 这个逃生舱，
//  也就是说玻璃化已经是强制的了；本工程本来就没用那个 key。
//
//  如果哪天某个签名真的变了，只需要改这一个文件。
// ============================================================================

extension View {

    /// 给任意视图套一层 Liquid Glass 背景。
    /// - Parameters:
    ///   - cornerRadius: 圆角；传 nil 表示用胶囊形
    ///   - tint: 玻璃染色，nil 为不染色
    ///   - interactive: 开启后玻璃会跟随触摸产生形变/高光，适合按钮
    @ViewBuilder
    func liquidGlass(
        cornerRadius: CGFloat? = 22,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            modernGlass(cornerRadius: cornerRadius, tint: tint, interactive: interactive)
        } else {
            legacyGlass(cornerRadius: cornerRadius, tint: tint)
        }
        #else
        legacyGlass(cornerRadius: cornerRadius, tint: tint)
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    @ViewBuilder
    fileprivate func modernGlass(
        cornerRadius: CGFloat?,
        tint: Color?,
        interactive: Bool
    ) -> some View {
        let glass: Glass = {
            var result: Glass = .regular
            if let tint { result = result.tint(tint) }
            if interactive { result = result.interactive() }
            return result
        }()

        if let cornerRadius {
            self.glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.glassEffect(glass, in: .capsule)
        }
    }
    #endif

    /// iOS 25 及更早：用毛玻璃材质模拟，视觉上接近但没有折射/形变
    @ViewBuilder
    fileprivate func legacyGlass(cornerRadius: CGFloat?, tint: Color?) -> some View {
        let shape = GlassShape.rounded(cornerRadius)
        self
            .background {
                shape.fill(.ultraThinMaterial)
                if let tint {
                    shape.fill(tint.opacity(0.18))
                }
            }
            .overlay {
                shape.strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            }
            .clipShape(shape)
    }
}

/// 把「圆角矩形 or 胶囊」统一成一个可复用的 Shape
/// （注意别叫 AnyShape —— SwiftUI 从 iOS 16 起自带同名类型，会冲突）
struct GlassShape: InsettableShape {
    private let radius: CGFloat?
    private var inset: CGFloat = 0

    static func rounded(_ radius: CGFloat?) -> GlassShape { GlassShape(radius: radius) }

    private init(radius: CGFloat?) { self.radius = radius }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        if let radius {
            return Path(roundedRect: r, cornerRadius: max(0, radius - inset), style: .continuous)
        }
        return Path(roundedRect: r, cornerRadius: r.height / 2, style: .continuous)
    }

    func inset(by amount: CGFloat) -> GlassShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}

// ---------------------------------------------------------------------------
//  容器：多个玻璃元素放在一起时，用它们才会互相融合 / 变形，
//  而不是各画各的。iOS 26 以下退化成普通的布局容器。
// ---------------------------------------------------------------------------

struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// ---------------------------------------------------------------------------
//  按钮样式：iOS 26 用系统的玻璃按钮，更早的系统退回 bordered
// ---------------------------------------------------------------------------

extension View {

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            self.legacyButton(prominent: prominent)
        }
        #else
        self.legacyButton(prominent: prominent)
        #endif
    }

    @ViewBuilder
    fileprivate func legacyButton(prominent: Bool) -> some View {
        if prominent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}
