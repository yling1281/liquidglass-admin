import SwiftUI
import UIKit

struct ReaderView: View {
    let bookID: UUID
    var startChapter: Int? = nil

    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss

    @State private var chapterIndex = 0
    @State private var chapterBody = ""
    @State private var progress: Double = 0
    @State private var chrome = true
    @State private var showSettings = false
    @State private var showTOC = false

    private var book: Book? { library.book(id: bookID) }
    private var settings: ReaderSettings { library.settings }
    private var background: ReaderBackground { settings.background }

    var body: some View {
        ZStack {
            background.color.ignoresSafeArea()

            ReaderTextView(
                text: chapterBody,
                settings: settings,
                chapterKey: chapterIndex,
                progress: $progress,
                onTap: {
                    withAnimation(.easeOut(duration: 0.18)) { chrome.toggle() }
                }
            )
            .ignoresSafeArea(.container, edges: .bottom)

            chromeLayer
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: bootstrap)
        .onDisappear(perform: persist)
        .sheet(isPresented: $showSettings) {
            ReaderSettingsView()
                .environmentObject(library)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTOC) {
            toc
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: 上下工具栏

    private var chromeLayer: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            bottomBar
        }
        .opacity(chrome ? 1 : 0)
        .allowsHitTesting(chrome)
        .animation(.easeOut(duration: 0.18), value: chrome)
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button {
                    persist()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(background.textColor)
                        .frame(width: 32, height: 32, alignment: .leading)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(book?.title ?? "")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(background.secondaryColor)
                        .lineLimit(1)
                    Text(chapterTitle)
                        .font(.system(size: 13, weight: .medium, design: .serif))
                        .foregroundColor(background.textColor)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    showTOC = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(background.textColor)
                        .frame(width: 32, height: 32)
                }

                Button {
                    showSettings = true
                } label: {
                    Text("Aa")
                        .font(.system(size: 14, weight: .medium, design: .serif))
                        .foregroundColor(background.textColor)
                        .frame(width: 32, height: 32)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 6)

            Hairline(color: background.textColor.opacity(0.12))
        }
        .background(background.color.opacity(0.97))
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Hairline(color: background.textColor.opacity(0.12))
            HStack {
                Button {
                    go(-1)
                } label: {
                    Text("上一章")
                        .font(.system(size: 12))
                        .foregroundColor(canGo(-1) ? background.textColor : background.secondaryColor.opacity(0.45))
                }
                .disabled(!canGo(-1))

                Spacer()

                Text("\(chapterIndex + 1) / \(max(chapterCount, 1))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(background.secondaryColor)

                Spacer()

                Button {
                    go(1)
                } label: {
                    Text("下一章")
                        .font(.system(size: 12))
                        .foregroundColor(canGo(1) ? background.textColor : background.secondaryColor.opacity(0.45))
                }
                .disabled(!canGo(1))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(background.color.opacity(0.97))
        }
    }

    private var chapterTitle: String {
        guard let b = book, b.chapters.indices.contains(chapterIndex) else { return "" }
        return b.chapters[chapterIndex].title
    }

    private var chapterCount: Int { book?.chapters.count ?? 0 }

    private func canGo(_ d: Int) -> Bool {
        let t = chapterIndex + d
        return t >= 0 && t < chapterCount
    }

    // MARK: 目录

    private var toc: some View {
        VStack(spacing: 0) {
            HStack {
                Eyebrow(text: "CONTENTS")
                Spacer()
                Text("\(chapterCount) 章")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(Ink.dim)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 12)

            Hairline()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(book?.chapters ?? []) { chapter in
                        Button {
                            jump(to: chapter.index)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(String(format: "%02d", chapter.index + 1))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(Ink.faint)
                                    .frame(width: 24, alignment: .leading)
                                Text(chapter.title)
                                    .font(.system(size: 14, design: .serif))
                                    .foregroundColor(chapter.index == chapterIndex ? Ink.black : Ink.dim)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if chapter.index == chapterIndex {
                                    Circle().fill(Ink.black).frame(width: 4, height: 4)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Hairline().padding(.leading, 20)
                    }
                }
                .padding(.bottom, 30)
            }
        }
        .background(Ink.paper)
    }

    // MARK: 状态

    private func bootstrap() {
        guard let b = book else { return }
        if let s = startChapter {
            chapterIndex = s
            progress = 0
        } else {
            chapterIndex = b.chapterIndex
            progress = b.chapterProgress
        }
        loadChapter()
    }

    private func loadChapter() {
        guard let b = book else { return }
        chapterBody = library.chapterText(b, chapterIndex)
    }

    private func jump(to index: Int) {
        guard index != chapterIndex else {
            showTOC = false
            return
        }
        persist()
        chapterIndex = index
        progress = 0
        loadChapter()
        showTOC = false
    }

    private func go(_ delta: Int) {
        guard canGo(delta) else { return }
        persist()
        chapterIndex += delta
        progress = 0
        loadChapter()
    }

    private func persist() {
        library.saveProgress(bookID: bookID, chapterIndex: chapterIndex, chapterProgress: progress)
    }
}

// MARK: - 正文（UITextView 承载，排版控制更细）

struct ReaderTextView: UIViewRepresentable {
    var text: String
    var settings: ReaderSettings
    var chapterKey: Int
    @Binding var progress: Double
    var onTap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.backgroundColor = .clear
        tv.showsVerticalScrollIndicator = false
        tv.textContainer.lineFragmentPadding = 0
        tv.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)
        context.coordinator.textView = tv
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        let c = context.coordinator
        c.onTap = onTap
        c.progress = $progress

        let sig = [
            settings.fontKey,
            String(settings.fontSize),
            String(settings.lineHeight),
            String(settings.paragraphSpacing),
            String(settings.margin),
            String(settings.indent),
            settings.backgroundKey,
            String(chapterKey)
        ].joined(separator: "|")

        guard c.signature != sig else { return }

        let newChapter = c.chapterKey != chapterKey
        c.signature = sig
        c.chapterKey = chapterKey

        // 首次进入要恢复上次的位置；之后换章才归零
        let keep: Double
        if !c.primed {
            keep = progress
            c.primed = true
        } else {
            keep = newChapter ? 0 : progress
        }
        tv.attributedText = attributed()
        tv.textContainerInset = UIEdgeInsets(
            top: 16,
            left: CGFloat(settings.margin),
            bottom: 90,
            right: CGFloat(settings.margin)
        )
        tv.layoutIfNeeded()
        let maxY = max(0, tv.contentSize.height - tv.bounds.height)
        tv.setContentOffset(CGPoint(x: 0, y: CGFloat(keep) * maxY), animated: false)
        c.lastSent = keep
    }

    private func attributed() -> NSAttributedString {
        let font = FontLibrary.uiFont(key: settings.fontKey, size: CGFloat(settings.fontSize))
        let p = NSMutableParagraphStyle()
        p.lineSpacing = max(0, CGFloat(settings.fontSize) * (CGFloat(settings.lineHeight) - 1))
        p.paragraphSpacing = CGFloat(settings.paragraphSpacing)
        if settings.indent {
            p.firstLineHeadIndent = CGFloat(settings.fontSize) * 2
        }
        return NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: settings.background.uiTextColor,
            .paragraphStyle: p
        ])
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        weak var textView: UITextView?
        var onTap: () -> Void = {}
        var progress: Binding<Double>?
        var signature = ""
        var chapterKey = -1
        var primed = false
        var lastSent = -1.0

        @objc func handleTap() { onTap() }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let maxY = max(1, scrollView.contentSize.height - scrollView.bounds.height)
            let p = min(max(Double(scrollView.contentOffset.y) / Double(maxY), 0), 1)
            if abs(p - lastSent) > 0.004 {
                lastSent = p
                progress?.wrappedValue = p
            }
        }
    }
}
