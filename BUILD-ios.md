# 编译 + 自签安装

## 1. 云端编译(推荐,不需要 Mac)

工程里带了 `.github/workflows/ios-unsigned-ipa.yml`。

1. 把这个目录推到 GitHub 仓库(**注意 `.github` 是隐藏文件夹**——
   网页拖拽传不上去,跟上次一样用 **Add file → Create new file**,
   文件名直接打 `.github/workflows/ios-unsigned-ipa.yml`,打斜杠会自动建目录)
2. Actions 页等它跑完(首次约 6~12 分钟,macOS runner 比 Linux 慢)
3. 底部 Artifacts 下载 `qrtool-unsigned-ipa` → 解压得到 `QrTool-unsigned.ipa`

**费用提醒:public 仓库跑 macOS runner 完全免费不限量;private 仓库
macOS 按 10 倍扣额度**(Free 计划 2000 分钟 = 只有 200 分钟 macOS)。
建议开 public,或者注意别频繁推。

### 编出来没有玻璃效果?

看 workflow 里 **Show toolchain** 那步的输出:

- `Xcode 26.x` / `iphoneos26.x` 或更高 → 正常,有 Liquid Glass
- 只有 `iphoneos18.x` → runner 的 Xcode 太老,代码走了降级分支
  (能编过,显示成毛玻璃)。把 `xcode-version: latest-stable`
  改成明确的版本号,或换更新的 runner 标签。

### 工程为什么没有 .xcodeproj

`.xcodeproj` 是几千行、带一堆随机 UUID 的文件,手写极易出错也没法 review。
工程里给的是等价的 `project.yml`,CI 会跑 `xcodegen generate` 生成。

有 Mac 的话本地也一样:

```bash
brew install xcodegen
xcodegen generate
open QrTool.xcodeproj
```

---

## 2. 用爱思助手自签安装

**可以,这条路是通的**,而且我特意让 CI 产出的是**未签名** IPA——
自签工具本来就要剥掉旧签名重签,未签名的反而更省事。

### 需要什么

- 一个 Apple ID(**免费的就行**,不用 $99 开发者账号)
- Windows 或 Mac 上的爱思助手,数据线连手机

### 大致流程

1. 爱思助手 → 工具箱 → **IPA 签名**
2. 选 `QrTool-unsigned.ipa`,登录 Apple ID
3. 建议**改一下 Bundle ID**(默认是 `com.qrtool.app`),
   比如加个后缀 `com.qrtool.app.yourname`,免得和别人的应用 ID 撞
4. 签名 → 安装到设备
5. 装完后手机上:**设置 → 通用 → VPN与设备管理 → 信任你的开发者证书**,
   不信任的话点开就闪退

### 免费 Apple ID 的限制(必须知道)

| 限制 | 说明 |
|---|---|
| **7 天有效期** | 到期后应用打不开,要重新签名安装。爱思助手有"自动续签",需要连着电脑 |
| **同时最多 3 个自签应用** | 超了要先删旧的 |
| **每 7 天最多 10 个 App ID** | 所以别反复改 Bundle ID 试 |
| 部分能力不可用 | App Groups、推送、CarPlay 等免费账号签不了 |

**好消息:这个 App 一个都不占。** 相机、相册、剪贴板、长按快捷方式
全都是免费签名支持的能力,不需要任何特殊 entitlement。

### 有开发者账号之后

$99/年的账号可以签 **1 年有效期**,而且能配 CI 全自动出正式签名的 IPA。
workflow 文件末尾的注释里写了改造步骤(证书转 base64 存 Secret、
建临时 keychain、换成 `xcodebuild archive` + `-exportArchive`)。

### 其它自签工具

Sideloadly、AltStore、TrollStore(需要特定系统版本)都能装这个未签名 IPA,
原理一样。爱思助手在 Windows 上最省事。

---

## 3. 常见构建错误

| 报错 | 原因 |
|---|---|
| `cannot find 'glassEffect' in scope` | Xcode 低于 26。`#if compiler(>=6.2)` 本该挡住,检查 Xcode 版本是不是被固定在旧版 |
| `No such module 'XcodeGen'` / `xcodegen: command not found` | brew 装 xcodegen 那步失败了,看日志 |
| `找不到 build/Build/Products/Release-iphoneos/QrTool.app` | 前面的 build 步骤其实失败了,往上翻真正的编译错误 |
| 装上后一打开就闪退 | 没在「VPN与设备管理」里信任证书 |
| 用了几天打不开了 | 免费签名 7 天到期,重签 |
| 点相机黑屏 | Info.plist 缺 `NSCameraUsageDescription`(本工程已有,除非你改过) |

---

## 4. 改包名

改 `project.yml` 里的 `PRODUCT_BUNDLE_IDENTIFIER` 即可,
Info.plist 用的是 `$(PRODUCT_BUNDLE_IDENTIFIER)` 变量,会自动跟着变。

**但快捷方式的 type 字符串不会自动变**——
`Info.plist` 里的 `com.qrtool.action.scan` / `.generate` 和
`App/QuickActions.swift` 里的常量必须保持一致。
这两处对不上的话,长按图标点了没反应(和 Android 版
`shortcuts.xml` 的 `targetPackage` 是同一类坑)。
它们只是标识符,不要求和 Bundle ID 相同,所以最省事的做法是**别动**。
