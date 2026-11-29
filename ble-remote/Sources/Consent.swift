import SwiftUI
import UIKit

/// 首次启动的同意闸门。同意的版本号存 UserDefaults，政策更新时改 `currentVersion` 即可重新征询。
final class ConsentStore: ObservableObject {
    static let currentVersion = "2026-11-29"
    private static let key = "legal.acceptedVersion"

    @Published var accepted: Bool

    init() {
        accepted = UserDefaults.standard.string(forKey: Self.key) == Self.currentVersion
    }

    func accept() {
        UserDefaults.standard.set(Self.currentVersion, forKey: Self.key)
        accepted = true
    }
}

/// 「不同意就退出」——先像正常退到后台那样收起来，再结束进程，避免黑屏定格。
func quitAfterDecline() {
    UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
        exit(0)
    }
}

struct ConsentGate: View {
    var onAccept: () -> Void
    var onDecline: () -> Void

    @Environment(\.openURL) private var openURL

    private var legalURL: String { "https://ble.lingyan.cyou/legal.html" }

    var body: some View {
        ZStack {
            Tone.paper.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Text("BEFORE YOU START")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1.8)
                    .foregroundColor(Tone.dim)

                Text("先说清楚三件事")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(Tone.ink)
                    .padding(.top, 14)

                Text("遥控台要把蓝牙指令发到你自己的设备上。用之前请确认下面的条款，点同意才能继续。")
                    .font(.system(size: 13))
                    .foregroundColor(Tone.dim)
                    .lineSpacing(6)
                    .padding(.top, 10)

                VStack(alignment: .leading, spacing: 15) {
                    fact("只控制你自己的设备", "请勿用于他人设备或任何违法用途。")
                    fact("不采集、不上传", "连接的设备、发出的指令只在你和设备之间，不经过服务器，也不记录。")
                    fact("控制有风险", "指令执行结果取决于设备固件。不要用于医疗、安全防护、载人或危险机械；使用时保持在视线内，随时准备断电。")
                }
                .padding(.top, 24)

                Rectangle().fill(Tone.line).frame(height: 0.5)
                    .padding(.vertical, 18)

                VStack(alignment: .leading, spacing: 0) {
                    legalRow("隐私政策", "privacy")
                    Rectangle().fill(Tone.line).frame(height: 0.5)
                    legalRow("用户协议", "terms")
                    Rectangle().fill(Tone.line).frame(height: 0.5)
                    legalRow("第三方 SDK 清单", "sdk")
                }

                Spacer(minLength: 16)

                Button(action: onAccept) {
                    Text("同意并继续")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Tone.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tone.ink)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onDecline) {
                    Text("不同意，退出")
                        .font(.system(size: 12.5))
                        .foregroundColor(Tone.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.plain)

                Text("点击「同意并继续」表示你已阅读并接受上述协议。不同意将无法使用本 App。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Tone.faint)
                    .lineSpacing(4)
            }
            .padding(.horizontal, 26)
            .padding(.top, 40)
            .padding(.bottom, 24)
        }
    }

    private func fact(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Tone.ink)
            Text(body)
                .font(.system(size: 12))
                .foregroundColor(Tone.dim)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func legalRow(_ title: String, _ anchor: String) -> some View {
        Button {
            if let u = URL(string: "\(legalURL)#\(anchor)") { openURL(u) }
        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(Tone.ink)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Tone.faint)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
