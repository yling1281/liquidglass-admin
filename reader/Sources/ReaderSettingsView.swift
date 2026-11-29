import SwiftUI
import UniformTypeIdentifiers

struct ReaderSettingsView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss

    @State private var showFontImporter = false
    @State private var showLegal = false
    @State private var showAbout = false

    private var s: ReaderSettings { library.settings }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "页 · v\(v)（\(b)） · 全部在本机"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Eyebrow(text: "APPEARANCE")
                    Spacer()
                    Button("完成") { dismiss() }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Ink.black)
                }
                .padding(.bottom, 16)

                // 跟随系统 / 白天 / 夜间
                Picker("", selection: $library.settings.appearance) {
                    ForEach(Appearance.allCases) { a in
                        Text(a.name).tag(a)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.bottom, 22)

                sectionLabel("阅读背景")
                backgroundSwatches
                    .padding(.bottom, 22)

                sectionLabel("阅读方式")
                readingModeList
                    .padding(.bottom, 22)

                Hairline()
                    .padding(.bottom, 22)

                sectionLabel("字体")
                fontChips
                    .padding(.bottom, 10)

                Button {
                    showFontImporter = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                        Text("导入字体文件（ttf / otf）")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(Ink.dim)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Ink.line, lineWidth: 1)
                    )
                }
                .buttonStyle(PressableStyle())
                .padding(.bottom, library.notice == nil ? 22 : 10)

                if let notice = library.notice {
                    Text(notice)
                        .font(.system(size: 11))
                        .foregroundColor(library.noticeIsError ? Ink.black : Ink.dim)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 22)
                }

                sliderRow("字号", value: $library.settings.fontSize, range: 14...30, step: 1, suffix: "pt")
                sliderRow("行距", value: $library.settings.lineHeight, range: 1.2...2.4, step: 0.05, suffix: "×")
                sliderRow("段距", value: $library.settings.paragraphSpacing, range: 0...28, step: 1, suffix: "pt")
                sliderRow("页边距", value: $library.settings.margin, range: 12...44, step: 1, suffix: "pt")

                Toggle(isOn: $library.settings.indent) {
                    Text("首行缩进两字")
                        .font(.system(size: 13))
                        .foregroundColor(Ink.black)
                }
                .tint(Ink.black)
                .padding(.vertical, 8)
                .padding(.bottom, 18)

                Hairline()
                    .padding(.bottom, 18)

                sectionLabel("预览")
                preview
                    .padding(.bottom, 30)

                Hairline()
                    .padding(.bottom, 18)

                sectionLabel("关于")
                VStack(spacing: 0) {
                    Button {
                        showAbout = true
                    } label: {
                        HStack {
                            Text("关于「页」")
                                .font(.system(size: 13))
                                .foregroundColor(Ink.black)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Ink.faint)
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Hairline()

                    Button {
                        showLegal = true
                    } label: {
                        HStack {
                            Text("隐私政策 · 用户协议 · 第三方 SDK 清单")
                                .font(.system(size: 13))
                                .foregroundColor(Ink.black)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Ink.faint)
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 12)

                Text(appVersion)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(Ink.faint)
                    .padding(.bottom, 40)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
        }
        .background(Ink.paper.ignoresSafeArea())
        .sheet(isPresented: $showFontImporter) {
            ImportSheet(types: ImportKind.font.types) { urls in
                library.importFiles(urls)
                // 新字体进来就顺手选上，省得再点一次
                if !library.noticeIsError, let fam = library.customFamilies.last {
                    library.settings.fontKey = "family:\(fam)"
                }
            }
        }
        .sheet(isPresented: $showLegal) {
            LegalView()
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
    }

    // MARK: 阅读方式

    private var readingModeList: some View {
        VStack(spacing: 0) {
            ForEach(ReadingMode.allCases) { m in
                Button {
                    library.settings.readingMode = m
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: m.glyph)
                            .font(.system(size: 13))
                            .foregroundColor(Ink.dim)
                            .frame(width: 20, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.name)
                                .font(.system(size: 13, weight: s.readingMode == m ? .medium : .regular))
                                .foregroundColor(Ink.black)
                            Text(m.detail)
                                .font(.system(size: 10.5))
                                .foregroundColor(Ink.faint)
                        }
                        Spacer(minLength: 6)
                        if s.readingMode == m {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Ink.black)
                        }
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if m != ReadingMode.allCases.last {
                    Hairline()
                }
            }
        }
    }

    // MARK: 背景色块

    private var backgroundSwatches: some View {
        HStack(spacing: 12) {
            ForEach(ReaderBackground.allCases) { bg in
                Button {
                    library.settings.backgroundKey = bg.rawValue
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(bg.color)
                                .frame(height: 44)
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Ink.line, lineWidth: 1)
                                .frame(height: 44)
                            if bg.rawValue == s.backgroundKey {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(bg.textColor)
                            }
                        }
                        Text(bg.name)
                            .font(.system(size: 9.5))
                            .foregroundColor(bg.rawValue == s.backgroundKey ? Ink.black : Ink.faint)
                    }
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    // MARK: 字体

    private var fontChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                fontChip(key: "system", label: "系统")
                fontChip(key: "serif", label: "衬线")
                ForEach(library.customFamilies, id: \.self) { family in
                    fontChip(key: "family:\(family)", label: family)
                }
            }
        }
    }

    private func fontChip(key: String, label: String) -> some View {
        let selected = s.fontKey == key
        return Button {
            library.settings.fontKey = key
        } label: {
            Text(label)
                .font(Font(FontLibrary.uiFont(key: key, size: 13)))
                .foregroundColor(selected ? Ink.paper : Ink.dim)
                .lineLimit(1)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? Ink.black : Color.clear))
                .overlay(Capsule().stroke(selected ? Color.clear : Ink.line, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: 行

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(Ink.dim)
            .padding(.bottom, 10)
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, suffix: String) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundColor(Ink.black)
                Spacer()
                Text(step < 1 ? String(format: "%.2f%@", value.wrappedValue, suffix) : "\(Int(value.wrappedValue))\(suffix)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Ink.dim)
            }
            Slider(value: value, in: range, step: step)
                .tint(Ink.black)
        }
        .padding(.bottom, 14)
    }

    // MARK: 预览

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("山不在高，有仙则名。水不在深，有龙则灵。斯是陋室，惟吾德馨。苔痕上阶绿，草色入帘青。")
                .font(Font(FontLibrary.uiFont(key: s.fontKey, size: CGFloat(s.fontSize))))
                .foregroundColor(s.background.textColor)
                .lineSpacing(max(0, CGFloat(s.fontSize) * (CGFloat(s.lineHeight) - 1)))
                .padding(.horizontal, CGFloat(s.margin) * 0.7)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(s.background.color)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Ink.line, lineWidth: 1)
        )
    }
}
