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

    /// 扫描到的设备（按 signal 排序），交给界面做选择
    var onDevices: (([(id: UUID, name: String, rssi: Int)]) -> Void)?

    private var discovered: [UUID: (peripheral: CBPeripheral, name: String, rssi: Int)] = [:]
    private var scanTimer: DispatchSourceTimer?
    private var autoReconnect = true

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
        discovered.removeAll()
        onState?("scanning", nil)
        onLog?("开始扫描，列出附近所有 BLE 设备")
        publishDevices()

        central?.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )

        scanTimer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.4, repeating: .milliseconds(600), leeway: .milliseconds(120))
        t.setEventHandler { [weak self] in self?.publishDevices() }
        t.resume()
        scanTimer = t
    }

    private func publishDevices() {
        let list = discovered.values
            .map { (id: $0.peripheral.identifier, name: $0.name, rssi: $0.rssi) }
            .sorted { $0.rssi > $1.rssi }
        onDevices?(list)
    }

    /// 列表里的「重新扫描」
    func rescan() {
        queue.async { [weak self] in
            guard let self, self.central?.state == .poweredOn else { return }
            self.central?.stopScan()
            self.beginScan()
        }
    }

    /// 用户点了某一台
    func connectTo(id: UUID) {
        queue.async { [weak self] in
            guard let self, let item = self.discovered[id] else { return }
            self.stopScanTimer()
            self.central?.stopScan()
            self.onLog?("连接 \(item.name)")
            self.peripheral = item.peripheral
            item.peripheral.delegate = self
            self.central?.connect(item.peripheral, options: nil)
        }
    }

    /// 关掉列表时停止扫描
    func stopScanOnly() {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopScanTimer()
            self.central?.stopScan()
            if self.peripheral == nil { self.onState?("idle", nil) }
        }
    }

    private func stopScanTimer() {
        scanTimer?.cancel()
        scanTimer = nil
    }

    /// 扫描期间名字常常是空的，统一补一个占位
    private func displayName(_ p: CBPeripheral, adv: [String: Any]) -> String {
        if let n = adv[CBAdvertisementDataLocalNameKey] as? String, !n.isEmpty { return n }
        if let n = p.name, !n.isEmpty { return n }
        return "未命名设备"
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
            onLog?("蓝牙已就绪，等网页发起扫描")
            onState?("idle", nil)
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
                        advertisementData adv: [String: Any],
                        rssi RSSI: NSNumber) {
        discovered[p.identifier] = (p, displayName(p, adv: adv), RSSI.intValue)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        onLog?("已连接，枚举服务")
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager,
                        didFailToConnect p: CBPeripheral,
                        error: Error?) {
        onLog?("连接失败：\(error?.localizedDescription ?? "未知")")
        onState?("error", nil)
        cleanup()
    }

    func centralManager(_ c: CBCentralManager,
                        didDisconnectPeripheral p: CBPeripheral,
                        error: Error?) {
        onLog?("连接断开")
        cleanup()
        onState?("disconnected", nil)
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = p.services, !services.isEmpty else {
            onLog?("这台设备没有可用的 GATT 服务")
            central?.cancelPeripheralConnection(p)
            return
        }
        onLog?("服务：" + services.map { $0.uuid.uuidString }.joined(separator: " "))

        if let svc = services.first(where: { $0.uuid == Proto.service }) {
            p.discoverCharacteristics([Proto.characteristic], for: svc)
        } else {
            onLog?("没有 FFE0，枚举全部特征找可写的")
            for s in services { p.discoverCharacteristics(nil, for: s) }
        }
    }

    func peripheral(_ p: CBPeripheral,
                    didDiscoverCharacteristicsFor s: CBService,
                    error: Error?) {
        guard writeChar == nil else { return }      // 已经定位到写入点了
        guard let chars = s.characteristics else { return }

        if let ch = chars.first(where: { $0.uuid == Proto.characteristic }) {
            finishConnect(p, ch: ch)
            return
        }
        // 兜底：没有 FFE1 就取第一个可写特征
        if let ch = chars.first(where: {
            $0.properties.contains(.writeWithoutResponse) || $0.properties.contains(.write)
        }) {
            onLog?("用兜底特征 \(ch.uuid.uuidString)（服务 \(s.uuid.uuidString)）")
            finishConnect(p, ch: ch)
        }
    }

    private func finishConnect(_ p: CBPeripheral, ch: CBCharacteristic) {
        writeChar = ch
        sendHandshake()
        startTimer()
        onLog?("已连上 \(p.name ?? "未命名")，特征 \(ch.uuid.uuidString)")
        onState?("connected", p.name ?? "未命名设备")
    }
}

// MARK: - 设备列表

/// 原生设备列表：扫描到的设备实时刷进来，点一行就连它。
final class DeviceSheet: UIViewController, UITableViewDataSource, UITableViewDelegate {

    var onPick: ((UUID) -> Void)?
    var onRescan: (() -> Void)?
    var onClose: (() -> Void)?

    private let table = UITableView(frame: .zero, style: .plain)
    private let footer = UILabel()
    private let rescanBtn = UIButton(type: .system)
    private var items: [(id: UUID, name: String, rssi: Int)] = []
    private var picked = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "选择设备"
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        title.translatesAutoresizingMaskIntoConstraints = false

        let sub = UILabel()
        sub.text = "附近所有 BLE 设备，信号强的在上面"
        sub.font = .systemFont(ofSize: 12)
        sub.textColor = .secondaryLabel
        sub.translatesAutoresizingMaskIntoConstraints = false

        table.dataSource = self
        table.delegate = self
        table.rowHeight = 58
        table.separatorInset = .zero
        table.translatesAutoresizingMaskIntoConstraints = false

        footer.text = "正在扫描…"
        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .tertiaryLabel
        footer.textAlignment = .center
        footer.translatesAutoresizingMaskIntoConstraints = false

        rescanBtn.setTitle("重新扫描", for: .normal)
        rescanBtn.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        rescanBtn.addTarget(self, action: #selector(tapRescan), for: .touchUpInside)
        rescanBtn.translatesAutoresizingMaskIntoConstraints = false

        [title, sub, table, footer, rescanBtn].forEach { view.addSubview($0) }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            table.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 16),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -10),

            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            footer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            footer.bottomAnchor.constraint(equalTo: rescanBtn.topAnchor, constant: -10),

            rescanBtn.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            rescanBtn.heightAnchor.constraint(equalToConstant: 34),
            rescanBtn.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
        ])
    }

    func update(_ list: [(id: UUID, name: String, rssi: Int)]) {
        items = list
        footer.text = list.isEmpty
            ? "还没扫到设备 —— 确认它开着、就在附近"
            : "\(list.count) 台 · 扫描中…"
        table.reloadData()
    }

    @objc private func tapRescan() { onRescan?() }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let item = items[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.text = item.name
        cell.textLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        cell.detailTextLabel?.text = "\(item.rssi) dBm · \(item.id.uuidString.prefix(8))"
        cell.detailTextLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let id = items[indexPath.row].id
        picked = true
        dismiss(animated: true) { [weak self] in self?.onPick?(id) }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !picked { onClose?() }
    }
}

// MARK: - 网页壳

final class ToyViewController: UIViewController, WKScriptMessageHandler {

    private var web: WKWebView!
    private let ble = BLEManager()
    private var sheet: DeviceSheet?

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
            if state == "connected" { self?.closeSheet() }
        }
        ble.onDevices = { [weak self] list in
            DispatchQueue.main.async { self?.sheet?.update(list) }
        }
        ble.onLog = { line in
            print("[BLE] \(line)")
        }
    }

    // MARK: 设备列表

    private func showSheet() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sheet == nil else { return }
            let s = DeviceSheet()
            s.onPick = { [weak self] id in self?.ble.connectTo(id: id) }
            s.onRescan = { [weak self] in self?.ble.rescan() }
            s.onClose = { [weak self] in
                self?.ble.stopScanOnly()
                self?.sheet = nil
            }
            if let pc = s.sheetPresentationController {
                pc.detents = [.medium(), .large()]
                pc.prefersGrabberVisible = true
                pc.preferredCornerRadius = 16
            }
            self.sheet = s
            self.present(s, animated: true)
        }
    }

    private func closeSheet() {
        DispatchQueue.main.async { [weak self] in
            self?.sheet?.dismiss(animated: true)
            self?.sheet = nil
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
            showSheet()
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
