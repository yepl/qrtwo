# 扫码工具 iOS 版 (QrTool)

Android 版的 Swift 重写。功能对齐:

- 长按图标 → **扫一扫** / **生成二维码** 两个快捷方式,外加最近扫到的 2 条动态项；冷/热启动都能正确路由
- 三个 Tab:扫一扫 / 生成 / 记录
- 相册选图识别、双指缩放、点击对焦、手电筒
- 扫码结果自动识别电话号码，支持呼叫、发信息、添加联系人和复制号码
- 生成内容与记录详情可编辑、可局部选择复制
- 按扫码/生成/全部范围导出 TXT、CSV、JSON 或带二维码图片的 PDF
- 统一使用系统分享面板，可保存到文件或交给飞书等已安装的分享扩展

**零第三方依赖**——扫码、识图、生成、存储全用系统框架。

部署目标 iOS 17.0,UI 适配 iOS 26 / 27 的 Liquid Glass。

新增功能的行为、隐私边界和验收用例见 [`FEATURES-v1.1.md`](FEATURES-v1.1.md)。

---

## 1. 这不是"把 Android 版编译一遍"

原来那份是 Kotlin + Android SDK,一行都不能复用。能对应上的只是概念:

| 功能 | Android | iOS |
|---|---|---|
| 实时扫码 | CameraX + ZXing(自己解 YUV) | `AVCaptureMetadataOutput`(**系统硬件解码**) |
| 相册识图 | ZXing + 手工降采样/旋转 | Vision `VNDetectBarcodesRequest` |
| 生成二维码 | ZXing `QRCodeWriter` | CoreImage `CIQRCodeGenerator` |
| 长按快捷方式 | `shortcuts.xml` + `ShortcutManagerCompat` | `UIApplicationShortcutItems` + `UIApplication.shortcutItems` |
| 剪贴板预检 | `getPrimaryClipDescription()` | `UIPasteboard.hasStrings` |
| 存储 | SQLiteOpenHelper | JSON 文件 + 原子写 |

**iOS 这边整体简单不少。** Android 上花了大力气处理的行填充、YUV 旋转、
二值化重试,在 iOS 上全归系统管——`AVCaptureMetadataOutput` 是硬件通路,
连图像数据都不用碰。

---

## 2. Liquid Glass 怎么做的兼容

### 核心问题:availability 检查救不了编译

`.glassEffect()`、`GlassEffectContainer`、`.buttonStyle(.glass)` 只存在于
**iOS 26 及更新的 SDK**。如果用 Xcode 25 或更早编译,这些符号根本不存在,
`if #available(iOS 26.0, *)` 也没用——那是运行期检查,编译期照样报
"cannot find 'glassEffect' in scope"。

所以必须用**编译期**开关:

```swift
#if compiler(>=6.2)          // Xcode 26 带 Swift 6.2,用它代理 SDK 版本
if #available(iOS 26.0, *) { // 再兜一层运行期检查
    self.glassEffect(glass, in: .rect(cornerRadius: r))
} else {
    self.legacyGlass(...)    // iOS 17~25 退回 .ultraThinMaterial
}
#else
self.legacyGlass(...)        // 老 Xcode 编译时连符号都不引用
#endif
```

### 全工程只有 `UI/Glass.swift` 一个文件碰 iOS 26 API

其余所有视图只调用自己封装的 `.liquidGlass()` / `.glassButton()` / `GlassGroup`。
这样万一某个签名变了,或者你要整体关掉玻璃效果,改一个文件就够。

三个封装:

| 封装 | iOS 26+ | iOS 17~25 回退 |
|---|---|---|
| `.liquidGlass(cornerRadius:tint:interactive:)` | `.glassEffect(_:in:)` | `.ultraThinMaterial` + 细描边 |
| `GlassGroup { }` | `GlassEffectContainer` | 普通容器 |
| `.glassButton(prominent:)` | `.buttonStyle(.glass / .glassProminent)` | `.bordered / .borderedProminent` |

`GlassEffectContainer` 那个尤其别漏:多个玻璃元素**只有放进同一个容器**
才会互相融合、变形,否则各画各的,凑近了看很假。扫码页底部那排按钮就是用它包的。

### 关于 iOS 27

WWDC 2026 上 Liquid Glass 做了第二轮打磨(系统级「玻璃强度」滑块、对比度修正)。
对这份代码来说**不需要改任何东西**:用新 SDK 重新编译就自动拿到新外观,
`.glassEffect()` 的调用方式没变,玻璃染色也会自动响应用户的强度设置。

两个要留意的:

- Xcode 27 移除了 `UIDesignRequiresCompatibility` 这个"保持旧外观"的逃生舱,
  玻璃化变成强制。本工程本来就没用那个 key,不受影响。
- **iOS 27 起 UIScene 生命周期是强制的**(Apple TN3187),老的
  UIApplicationDelegate-only 启动路径会直接崩。本工程用 SwiftUI `App`
  + `SceneDelegate` 桥接,Info.plist 里也有 `UIApplicationSceneManifest`,
  是合规写法。

### 一个和 Android 相反的坑

二维码本身**不能**套玻璃效果。半透明 + 折射会直接把码毁掉,扫不出来。
所以 `QRDetailView` 里那张码是强制白底 + 不透明圆角卡片,只有周围的
说明文字和按钮才是玻璃。深色模式下尤其要注意这点。

---

## 3. 目录结构

```
QrTool/
├── Info.plist                  权限说明 / 静态快捷方式 / SceneManifest
├── App/
│   ├── QrToolApp.swift         @main
│   ├── RootView.swift          三个 Tab + 首启说明弹窗
│   ├── SceneDelegate.swift     快捷方式回调桥接
│   ├── QuickActions.swift      静态 + 动态快捷方式
│   └── Settings.swift          偏好(自动读剪贴板开关)
├── Model/
│   ├── Record.swift
│   ├── RecordStore.swift       JSON 持久层
│   ├── ContentDetector.swift   电话号码等语义识别
│   └── Exporter.swift          TXT / CSV / JSON / PDF
├── Scan/
│   ├── ScanView.swift
│   ├── CameraSession.swift     AVFoundation
│   ├── CameraPreview.swift     UIViewRepresentable
│   └── ImageBarcodeDecoder.swift  Vision
├── Generate/
│   ├── GenerateView.swift
│   ├── QRDetailView.swift      展示 + 分享
│   ├── QRCodeGenerator.swift   CoreImage
│   └── Pasteboard.swift
├── History/
│   └── HistoryView.swift
├── Export/
│   └── ExportView.swift        范围与格式选择
└── UI/
    ├── Glass.swift             ← 唯一碰 iOS 26 API 的文件
    ├── EditableRecordView.swift
    ├── PhoneActionsView.swift
    └── ResultSheet.swift
```

---

## 4. 踩坑点

### 4.1 剪贴板:和 Android 是同一套思路

iOS 也**没有**可以提前申请的剪贴板权限。规则:

- 只有 App 在前台才能访问剪贴板。
- iOS 16 起,读取**其他 App** 放进来的内容会弹一次「允许粘贴」;
  读取本 App 自己复制的不弹。
- **`hasStrings` 只查元数据,完全不弹窗。**

所以进「生成」页只做 `Pasteboard.peek()`(内部是 `hasStrings`),
据此把按钮点亮或置灰,等用户点了才 `readText()`。
和 Android 用 `getPrimaryClipDescription()` 预检是完全对应的。

首启弹窗把这套规则讲清楚(**不是**权限申请),里面带自动读取开关,默认关。

### 4.2 AVCaptureMetadataOutput 的两个必崩点

```swift
session.addOutput(output)                    // 必须先 addOutput
output.metadataObjectTypes = [...]           // 再设 types,反了直接崩
```

而且只能设 `availableMetadataObjectTypes` 里有的类型,设了不支持的也崩。
代码里是 `supportedTypes.filter { available.contains($0) }`。

### 4.3 变焦超范围会崩,`try?` 接不住

`device.videoZoomFactor` 超出 `[minAvailableVideoZoomFactor, maxAvailableVideoZoomFactor]`
时抛的是 **NSException**,不是 Swift error,`try?` 完全接不住,直接闪退。
必须自己 clamp。(和 Android 上 `setZoomRatio` 静默失败正好相反——
那边是不崩但不生效,更难查;这边是直接崩,更好查。)

### 4.4 对焦坐标别自己算

预览是 `resizeAspectFill`,有裁剪和缩放。用
`previewLayer.captureDevicePointConverted(fromLayerPoint:)` 换算,
自己按比例算在非 16:9 屏上会偏。

### 4.5 CIQRCodeGenerator 不写 ECI

Android 那版显式设了 `CHARACTER_SET = UTF-8`,ZXing 会写入 ECI 000026。
CoreImage 没有这个选项,只是把字节塞进去。微信、支付宝、系统相机都能自动
识别 UTF-8,实测没问题;但如果遇到某些老式工业扫码枪按 GBK 解出乱码,
原因就在这里。

放大时记得 `.samplingNearest()`,否则 CIImage 缩放会做插值平滑,
边缘发灰、扫描率下降。展示端再配一个 `.interpolation(.none)`。

### 4.6 UIImage.Orientation ≠ CGImagePropertyOrientation

两个枚举的 rawValue **不是**一一对应的,不能直接转,必须显式 switch 映射。
搞错了横拍的照片就识别不出来。

### 4.7 `@AppStorage` 不能放进 ObservableObject

它是 `DynamicProperty`,只在 View 里有效。放进 `ObservableObject` 不会触发
`objectWillChange`,改了界面不刷新。`Settings.swift` 用的是
`@Published` + `UserDefaults`。

### 4.8 别把类型命名成 `AnyShape`

SwiftUI 从 iOS 16 起自带同名类型,会冲突。工程里叫 `GlassShape`。

---

## 5. 数字

- QR 版本 40、纠错 M:**2331 字节**上限(L=2953 / Q=1663 / H=1273)。
  中文按 UTF-8 算 3 字节,纯中文约 777 字。超限会提示而不是崩。
- 静区:屏幕显示 1 个模块(CIQRCodeGenerator 自带),
  **导出/分享用 4 个模块**(标准静区),否则别人从相册扫容易失败。
- 记录上限 5000 条,超了从尾部丢弃。
- 动态快捷方式 2 条:iOS 长按最多显示 4 个,静态的已占 2 个。

---

## 6. 后续可做

- **`UIPasteControl`(iOS 16+)**:用户点它读剪贴板**完全不弹窗**,
  比现在的普通按钮更好。没直接做进去是因为它要配
  `UIPasteConfiguration` + `paste(itemProviders:)`,而这份代码我没法在本地编译验证,
  不想把不确定的东西塞进"一次就要 CI 编过"的工程里。
- Vision 新版 `DetectBarcodesRequest`(iOS 18+ 的 async API),
  现在用的 `VNDetectBarcodesRequest` 已标记废弃但仍可用,且兼容 iOS 17。
- Icon Composer(.icon)做分层玻璃图标,现在是普通 1024 PNG。
- App Intents / 小组件、批量连扫、WiFi 和 vCard 码的结构化解析。
