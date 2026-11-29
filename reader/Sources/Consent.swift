import SwiftUI
import UIKit

/// 首次启动的同意闸门。
/// 同意的版本号存在 UserDefaults 里；隐私政策改动时把 `currentVersion` 改掉，
/// 用户下次打开会重新被要求同意。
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

/// 「不同意就退出」——先让 App 像正常退到后台那样收起来，再结束进程，
/// 直接 exit 会留下一个黑屏定格，观感很差。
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

    private var legalURL: String { "https://reader.lingyan.cyou/legal.html" }

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "BEFORE YOU START")

                Text("先说清楚两件事")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundColor(Ink.black)
                    .padding(.top, 14)

                Text("「页」是一个纯本地阅读器。用之前需要你确认下面的条款，点同意才能继续。")
                    .font(.system(size: 13))
                    .foregroundColor(Ink.dim)
                    .lineSpacing(6)
                    .padding(.top, 10)

                VStack(alignment: .leading, spacing: 16) {
                    fact("不收集任何个人信息", "没有账号、没有统计、没有广告，也没有设备指纹。")
                    fact("书和进度只存在本机", "导入的正文、章节、标签、阅读位置都保存在 App 沙盒里，不上传、不同步。")
                    fact("只联网一次", "启动时向 reader.lingyan.cyou 请求一次版本号判断是否要更新，不携带任何数据。")
                }
                .padding(.top, 26)

                Hairline()
                    .padding(.vertical, 20)

                VStack(alignment: .leading, spacing: 0) {
                    legalRow("隐私政策", "privacy")
                    Hairline()
                    legalRow("用户协议", "terms")
                    Hairline()
                    legalRow("第三方 SDK 清单", "sdk")
                }

                Spacer(minLength: 20)

                Button(action: onAccept) {
                    Text("同意并继续")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Ink.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.black)
                        )
                }
                .buttonStyle(PressableStyle())

                Button(action: onDecline) {
                    Text("不同意，退出")
                        .font(.system(size: 12.5))
                        .foregroundColor(Ink.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 2)

                Text("点击「同意并继续」表示你已阅读并接受上述协议。不同意将无法使用本 App。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Ink.faint)
                    .lineSpacing(4)
                    .padding(.top, 4)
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
                .foregroundColor(Ink.black)
            Text(body)
                .font(.system(size: 12))
                .foregroundColor(Ink.dim)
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
                    .foregroundColor(Ink.black)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Ink.faint)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
