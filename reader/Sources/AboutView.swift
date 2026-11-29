import SwiftUI
import UIKit

/// 关于页：图标（点一下会转）、版本、官网、联系方式、条款。
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showLegal = false

    @State private var turn: Double = 0
    @State private var pop: CGFloat = 1
    @State private var copied = false

    static let site = "https://reader.lingyan.cyou"
    static let mail = "xiaolinggzs@163.com"
    static let qq = "3113105903"

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Eyebrow(text: "ABOUT")
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Text("完成")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Ink.black)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 30)

                    logoBlock
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 22)

                    Text("页")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(Ink.black)
                        .frame(maxWidth: .infinity)
                    Text("PageReader · v\(version)（\(build)）")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(Ink.faint)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)

                    Text("一个只在本机读书的阅读器。导入 TXT / Markdown / EPUB，自动分章，字体、背景、翻页方式都能改，书和进度都不离开这台设备。")
                        .font(.system(size: 12.5))
                        .foregroundColor(Ink.dim)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 18)

                    Hairline()
                        .padding(.vertical, 20)

                    // 联系
                    VStack(spacing: 0) {
                        row(glyph: "globe", title: "官网", value: "reader.lingyan.cyou") {
                            open(Self.site)
                        }
                        Hairline()
                        row(glyph: "envelope", title: "邮箱", value: Self.mail) {
                            open("mailto:\(Self.mail)")
                        }
                        Hairline()
                        row(glyph: "bubble.left", title: "QQ", value: copied ? "已复制" : Self.qq) {
                            UIPasteboard.general.string = Self.qq
                            withAnimation(.easeOut(duration: 0.15)) { copied = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                withAnimation(.easeOut(duration: 0.2)) { copied = false }
                            }
                        }
                        Hairline()
                        row(glyph: "doc.text", title: "条款与政策", value: "隐私 · 协议 · SDK") {
                            showLegal = true
                        }
                    }

                    Text("运营者：小零工作室　备案号：赣ICP备2026025289号-1")
                        .font(.system(size: 10))
                        .foregroundColor(Ink.faint)
                        .padding(.top, 18)

                    Text("更新走官网的版本文件，装好新版即可覆盖，书架和进度都保留。")
                        .font(.system(size: 10))
                        .foregroundColor(Ink.faint)
                        .lineSpacing(4)
                        .padding(.top, 6)
                        .padding(.bottom, 40)
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)
            }
        }
        .sheet(isPresented: $showLegal) {
            LegalView()
        }
    }

    // MARK: 图标

    private var logoBlock: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.interpolatingSpring(stiffness: 110, damping: 11)) {
                turn += 360
            }
            withAnimation(.easeOut(duration: 0.12)) { pop = 0.92 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.55)) { pop = 1 }
            }
        } label: {
            Group {
                if let ui = UIImage(named: "Logo") {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        Rectangle().fill(Ink.black)
                        Text("页")
                            .font(.system(size: 44, weight: .semibold, design: .serif))
                            .foregroundColor(Ink.paper)
                    }
                }
            }
            .frame(width: 96, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Ink.line, lineWidth: 1)
            )
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(pop)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("页 图标，点一下会转")
    }

    // MARK: 行

    private func row(glyph: String, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: glyph)
                    .font(.system(size: 13))
                    .foregroundColor(Ink.dim)
                    .frame(width: 20, alignment: .leading)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(Ink.black)
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Ink.faint)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(Ink.faint)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url)
    }
}
