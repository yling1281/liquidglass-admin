# 遥控台 · iOS 壳

网页版的 iPhone 外挂：`WKWebView` 装同一份 `index.html`，蓝牙交给原生 `CoreBluetooth`，
网页通过 `window.webkit.messageHandlers.toy` 这个桥发命令。

网页本身在 [`Resources/index.html`](Resources/index.html)，和仓库外的 `web/index.html` 是同一份。

## 为什么需要壳

iOS 不开放 Web Bluetooth，Safari 和所有 iOS 浏览器都拿不到蓝牙。
所以分工是：网页只管界面，原生负责扫描、连接、每 100ms 重发指令。

## 构建

不用 Mac：推 main 就触发 GitHub Actions（`macos-26` runner），约 80 秒出包。

```
Actions → 最新一轮 → Release 里的 BLECtrl-unsigned.ipa
```

Release 资产免登录可下载，iPhone 上直接点就能存。装的时候用全能签 / Sideloadly / AltStore 自签。

工程文件是 `project.yml`（XcodeGen），`.xcodeproj` 不提交；
图标由 `scripts/make_icon.py` 在 CI 里现场画，也不提交。

本机有 Mac 的话：

```bash
brew install xcodegen && xcodegen generate
open BLECtrl.xcodeproj
```

## 换设备要改的地方

`Sources/ToyBridge.swift` 顶部的 `enum Proto`：

```swift
static let service = CBUUID(string: "FFE0")
static let characteristic = CBUUID(string: "FFE1")
static let handshake: [Data] = [...]
static func front(mode:level:) -> Data
static func back(level:) -> Data
static let stop: [Data] = [...]
```

和网页版「协议设置」里的默认值是同一套。只改一边的话，两个端会连同一个设备却发不同的包。

选设备也在这里：`BLEManager.namePrefix`，留空表示「优先选有名字的那个」。
`FFE0` 是通用串口服务，同一屋子有同类设备时建议填名字前缀。

## 权限

`Sources/Info.plist` 已包含：

- `NSBluetoothAlwaysUsageDescription` —— 弹权限框的说明文字
- `UIBackgroundModes: bluetooth-central` —— 锁屏后继续维持连接（系统仍可能挂起）
- `UIRequiredDeviceCapabilities: bluetooth-le`

## 安全边界

- 停止包连发 0.62 秒再清空，避免设备漏收
- 10 分钟无新指令自动停
- App 退到后台时定时器会被系统挂起，此时不会继续发指令

仅用于控制你自己的设备。
