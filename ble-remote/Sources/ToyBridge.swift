//
//  ToyBridge.swift
//  iOS App 壳：WKWebView 装网页 + CoreBluetooth 发指令
//
//  用法：把本文件与 web/index.html 一起拖进 Xcode 工程，
//        把 Info.plist 的 NSBluetoothAlwaysUsageDescription 补上（见 Info.plist.additions.txt），
//        然后让根控制器变成 ToyViewController。
//

import UIKit
import WebKit
import CoreBluetooth

// MARK: - 协议（换成你自己的设备就改这里）

enum Proto {
    static let service = CBUUID(string: "FFE0")
    static let characteristic = CBUUID(string: "FFE1")

    /// 连上后先发的握手包（顺序不能乱）
    static let handshake: [Data] = [
        Data([0x55, 0x04, 0x00, 0x00, 0x01, 0xFF, 0xAA]),
        Data([0x55, 0x04, 0x00, 0x00, 0x00, 0x00, 0xAA]),
        Data([0x55, 0x03, 0x00, 0x00, 0x00, 0x00]),
    ]

    /// 前端：模式 1–8，强度 1–10
    static func front(mode: Int, level: Int) -> Data {
        Data([0x55, 0x09, 0x00, 0x00, UInt8(clamping: mode), UInt8(clamping: level), 0x00])
    }

    /// 后端：强度 1–10
    static func back(level: Int) -> Data {
        Data([0x55, 0x03, UInt8(clamping: level), 0x00, 0x00, 0x00])
    }

    /// 停止包（两个都发，且要连发几次）
    static let stop: [Data] = [
        Data([0x55, 0x09, 0x00, 0x00, 0x00, 0x00, 0x00]),
        Data([0x55, 0x03, 0x00, 0x00, 0x00, 0x00]),
    ]
}

// MARK: - 蓝牙

final class BLEManager: NSObject {

    /// 状态回给网页：off / scanning / connected / disconnected / error
    var onState: ((String, String?) -> Void)?
    var onLog: ((String) -> Void)?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var timer: DispatchSourceTimer?

    /// 所有 GATT 操作都放在这条串行队列上，避免写命令互相打断
    private let queue = DispatchQueue(label: "toy.ble.serial")

    private var frontOn = false
    private var frontMode = 1
    private var frontLevel = 3
    private var backOn = false
    private var backLevel = 3

    private var current: [Data] = []
    private var lastCmdAt = Date()
    private var idleLimit: TimeInterval = 10 * 60      // 10 分钟无操作自动停

    private var candidates: [CBPeripheral] = []
    private var seen = Set<UUID>()
    private var pickWork: DispatchWorkItem?
    private var autoReconnect = true

    /// 设备名前缀。留空表示“优先选有名字的那个”。
    /// 建议改成你设备的名字开头，能有效避免连到邻居的同类设备。
    private let namePrefix = ""

    // MARK: 对外

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.central == nil {
                self.central = CBCentralManager(delegate: self, queue: self.queue)
            } else if self.central?.state == .poweredOn {
                self.beginScan()
            } else {
                self.onState?("scanning", nil)
            }
        }
    }

    func front(mode: Int, level: Int) {
        queue.async { [weak self] in
            guard let self else { return }
            self.frontOn = true
            self.frontMode = max(1, min(8, mode))
            self.frontLevel = max(1, min(10, level))
            self.backOn = false
            self.rebuild()
        }
    }

    func back(level: Int) {
        queue.async { [weak self] in
            guard let self else { return }
            self.backOn = true
            self.backLevel = max(1, min(10, level))
            self.frontOn = false
            self.rebuild()
        }
    }

    func stopAll() {
        queue.async { [weak self] in self?.doStop() }
    }

    func stopAndDisconnect() {
        queue.async { [weak self] in
            guard let self else { return }
            self.doStop()
            self.autoReconnect = false
            self.queue.asyncAfter(deadline: .now() + 0.7) {
                if let p = self.peripheral { self.central?.cancelPeripheralConnection(p) }
                self.cleanup()
                self.onState?("off", nil)
                self.autoReconnect = true
            }
        }
    }

    // MARK: 内部

    private func doStop() {
        frontOn = false
        backOn = false
        current = Proto.stop
        lastCmdAt = Date()
        writeCurrent()
        queue.asyncAfter(deadline: .now() + 0.62) { [weak self] in
            self?.current = []
        }
        onLog?("停止")
    }

    private func rebuild() {
        var pk: [Data] = []
        if frontOn { pk.append(Proto.front(mode: frontMode, level: frontLevel)) }
        if backOn { pk.append(Proto.back(level: backLevel)) }
        current = pk
        lastCmdAt = Date()
        writeCurrent()
        onLog?("指令 " + pk.map { $0.map { String(format: "%02X", $0) }.joined(separator: " ") }.joined(separator: " / "))
    }

    private func beginScan() {
        candidates.removeAll()
        seen.removeAll()
        onState?("scanning", nil)
        onLog?("开始扫描（2.5 秒内收集候选）")

        central?.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )

        pickWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.pickAndConnect() }
        pickWork = work
        queue.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    private func pickAndConnect() {
        central?.stopScan()

        let named = candidates.filter { !($0.name ?? "").isEmpty }
        var best: CBPeripheral?
        if !namePrefix.isEmpty {
            best = named.first { ($0.name ?? "").hasPrefix(namePrefix) } ?? named.first
        } else {
            best = named.first
        }
        guard let target = best else {
            onLog?("没扫到有名字的设备，重试")
            onState?("error", nil)
            retryLater()
            return
        }

        onLog?("连接 \(target.name ?? "未命名")")
        peripheral = target
        target.delegate = self
        central?.connect(target, options: nil)
    }

    private func retryLater() {
        guard autoReconnect else { return }
        queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.central?.state == .poweredOn else { return }
            self.beginScan()
        }
    }

    private func sendHandshake() {
        for (i, packet) in Proto.handshake.enumerated() {
            queue.asyncAfter(deadline: .now() + Double(i) * 0.04) { [weak self] in
                guard let self, let p = self.peripheral, let ch = self.writeChar else { return }
                p.writeValue(packet, for: ch, type: .withoutResponse)
            }
        }
    }

    private func startTimer() {
        stopTimer()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        timer = t
        onLog?("开始每 100ms 重发")
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        guard !current.isEmpty else { return }
        if Date().timeIntervalSince(lastCmdAt) > idleLimit {
            onLog?("无操作超时，自动停")
            doStop()
            return
        }
        writeCurrent()
    }

    private func writeCurrent() {
        guard let p = peripheral, let ch = writeChar, p.state == .connected else { return }
        for d in current {
            p.writeValue(d, for: ch, type: .withoutResponse)
        }
    }

    private func cleanup() {
        stopTimer()
        peripheral = nil
        writeChar = nil
        current = []
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            onLog?("蓝牙已就绪")
            beginScan()
        case .unauthorized:
            onState?("error", nil)
            onLog?("没有蓝牙权限，检查 Info.plist 的 NSBluetoothAlwaysUsageDescription")
        case .poweredOff:
            onState?("off", nil)
            onLog?("蓝牙未打开")
        default:
            break
        }
    }

    func centralManager(_ c: CBCentralManager,
                        didDiscover p: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard !seen.contains(p.identifier) else { return }
        seen.insert(p.identifier)
        candidates.append(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        onLog?("已连接，找服务")
        p.discoverServices([Proto.service])
    }

    func centralManager(_ c: CBCentralManager,
                        didFailToConnect p: CBPeripheral,
                        error: Error?) {
        onLog?("连接失败：\(error?.localizedDescription ?? "未知")")
        onState?("error", nil)
        retryLater()
    }

    func centralManager(_ c: CBCentralManager,
                        didDisconnectPeripheral p: CBPeripheral,
                        error: Error?) {
        onLog?("连接断开")
        cleanup()
        onState?("disconnected", nil)
        retryLater()
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let svc = p.services?.first(where: { $0.uuid == Proto.service }) else {
            // FFE0 是很多小设备共用的服务，扫到别人了 —— 断开重扫
            onLog?("这台设备没有 FFE0，换一个")
            central?.cancelPeripheralConnection(p)
            return
        }
        p.discoverCharacteristics([Proto.characteristic], for: svc)
    }

    func peripheral(_ p: CBPeripheral,
                    didDiscoverCharacteristicsFor s: CBService,
                    error: Error?) {
        guard let ch = s.characteristics?.first(where: { $0.uuid == Proto.characteristic }) else {
            onLog?("没找到 FFE1")
            central?.cancelPeripheralConnection(p)
            return
        }
        writeChar = ch
        sendHandshake()
        startTimer()
        onState?("connected", p.name)
    }
}

// MARK: - 网页壳

final class ToyViewController: UIViewController, WKScriptMessageHandler {

    private var web: WKWebView!
    private let ble = BLEManager()

    override func viewDidLoad() {
        super.viewDidLoad()

        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.userContentController.add(self, name: "toy")

        web = WKWebView(frame: .zero, configuration: cfg)
        web.translatesAutoresizingMaskIntoConstraints = false
        web.scrollView.bounces = false
        // 页面自己用 env(safe-area-inset-*) 留白，所以不要系统再插一次
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.039, green: 0.043, blue: 0.059, alpha: 1)
        view.addSubview(web)

        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: view.topAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        // 资源可能被平铺到 bundle 根，也可能保留 Resources/ 子目录，两种都认
        let candidates = [
            Bundle.main.url(forResource: "index", withExtension: "html"),
            Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Resources"),
        ].compactMap { $0 }

        guard let url = candidates.first else {
            assertionFailure("index.html 没有加进 Bundle")
            return
        }
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())

        ble.onState = { [weak self] state, name in
            self?.sendEvent(state: state, name: name)
        }
        ble.onLog = { line in
            print("[BLE] \(line)")
        }
    }

    deinit {
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "toy")
    }

    // 网页 → 原生
    func userContentController(_ controller: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "toy",
              let body = message.body as? [String: Any],
              let cmd = body["cmd"] as? String else { return }

        switch cmd {
        case "on":
            ble.start()
        case "front":
            ble.front(mode: body["mode"] as? Int ?? 1,
                      level: body["level"] as? Int ?? 3)
        case "back":
            ble.back(level: body["level"] as? Int ?? 3)
        case "stop":
            ble.stopAll()
        case "off":
            ble.stopAndDisconnect()
        default:
            break
        }
    }

    // 原生 → 网页
    private func sendEvent(state: String, name: String? = nil) {
        var js = "window.__toyEvent && window.__toyEvent({state:'\(state)'"
        if let name, !name.isEmpty {
            let safe = name.replacingOccurrences(of: "'", with: "\\'")
            js += ",name:'\(safe)'"
        }
        js += "})"
        DispatchQueue.main.async { [weak self] in
            self?.web.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}
