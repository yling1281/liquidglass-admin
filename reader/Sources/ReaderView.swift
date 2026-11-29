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
    @State private var showMenu = false
    @State private var loaded = false
    @State private var lastSync = Date.distantPast
    @State private var lastPersist = Date.distantPast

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
                },
                onEdge: { dir in
                    go(dir)
                }
            )
            .ignoresSafeArea(.container, edges: .bottom)

            chromeLayer
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: bootstrap)
        .onDisappear {
            persist()
            LiveReading.shared.end()
        }
        .onChange(of: chapterBody) { _ in
            loaded = true
        }
        .onChange(of: chapterIndex) { _ in
            syncActivity(force: true)
        }
        .onChange(of: progress) { _ in
            syncActivity()
            autosave()
        }
        .sheet(isPresented: $showSettings) {
            ReaderSettingsView()
                .environmentObject(library)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showTOC) {
            toc
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showMenu) {
            ReaderMenuView(bookID: bookID) {
                // 书删掉了，等菜单收回去再把阅读页弹掉
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
            }
            .environmentObject(library)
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

                Button {
                    showMenu = true
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .medium))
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

                HStack(spacing: 8) {
                    Text("\(chapterIndex + 1) / \(max(chapterCount, 1))")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(background.secondaryColor)
                    Text("·")
                        .font(.system(size: 10))
                        .foregroundColor(background.secondaryColor.opacity(0.6))
                    Text("\(Int(overallProgress * 100))%")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(background.secondaryColor)
                }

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

    private var overallProgress: Double {
        guard chapterCount > 0 else { return 0 }
        let done = Double(chapterIndex) + min(max(progress, 0), 1)
        return min(max(done / Double(chapterCount), 0), 1)
    }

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
            chapterIndex = min(max(s, 0), max(b.chapters.count - 1, 0))
            progress = 0
        } else {
            chapterIndex = min(max(b.chapterIndex, 0), max(b.chapters.count - 1, 0))
            progress = b.chapterProgress
        }
        library.markOpened(bookID)
        loadChapter()
        syncActivity(force: true)
    }

    /// 灵动岛 / 锁屏卡片。进度这类高频变化做 1.5 秒节流，翻章立刻推。
    private func syncActivity(force: Bool = false) {
        guard let b = book, !chapterBody.isEmpty else { return }
        let now = Date()
        if !force, now.timeIntervalSince(lastSync) < 1.5 { return }
        lastSync = now
        LiveReading.shared.show(
            bookID: bookID,
            title: b.title,
            chapter: chapterTitle,
            progress: overallProgress,
            chapterIndex: chapterIndex + 1,
            chapterCount: chapterCount
        )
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
        guard loaded || !chapterBody.isEmpty else { return }
        library.saveProgress(bookID: bookID, chapterIndex: chapterIndex, chapterProgress: progress)
        lastPersist = Date()
    }

    /// 边读边存：每 6 秒落一次盘，强杀进程也不会丢掉刚读的那几页。
    private func autosave() {
        guard Date().timeIntervalSince(lastPersist) > 6 else { return }
        persist()
    }
}

// MARK: - 正文（UITextView 承载，排版与翻页都自己控）

struct ReaderTextView: UIViewRepresentable {
    var text: String
    var settings: ReaderSettings
    var chapterKey: Int
    @Binding var progress: Double
    var onTap: () -> Void
    var onEdge: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.backgroundColor = .clear
        tv.showsVerticalScrollIndicator = false
        tv.textContainer.lineFragmentPadding = 0
        tv.delegate = context.coordinator

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)

        for dir: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
            let s = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSwipe(_:)))
            s.direction = dir
            s.cancelsTouchesInView = false
            s.delegate = context.coordinator
            tv.addGestureRecognizer(s)
        }

        context.coordinator.textView = tv
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        let c = context.coordinator
        c.onTap = onTap
        c.onEdge = onEdge
        c.progress = $progress

        // 正文本身也必须进签名：首章（chapterKey 一直是 0）若只比章节号，
        // 正文从空串变成真正内容时这里会被 guard 挡掉，页面就一直是白的。
        let sig = [
            settings.fontKey,
            String(settings.fontSize),
            String(settings.lineHeight),
            String(settings.paragraphSpacing),
            String(settings.margin),
            String(settings.indent),
            settings.backgroundKey,
            settings.readingMode.rawValue,
            String(chapterKey),
            String(text.count)
        ].joined(separator: "|")

        guard c.signature != sig else { return }

        let newChapter = c.chapterKey != chapterKey
        c.signature = sig
        c.chapterKey = chapterKey
        c.mode = settings.readingMode

        // 首次进入要恢复上次的位置；之后换章才归零
        let keep: Double
        if !c.primed {
            keep = progress
            c.primed = true
        } else {
            keep = newChapter ? 0 : progress
        }

        tv.isScrollEnabled = !settings.readingMode.isPaged
        tv.attributedText = attributed()
        let paged = settings.readingMode.isPaged
        tv.textContainerInset = UIEdgeInsets(
            top: 18,
            left: CGFloat(settings.margin),
            bottom: paged ? 26 : 90,
            right: CGFloat(settings.margin)
        )
        tv.layoutIfNeeded()

        let bounded = min(max(keep, 0), 1)
        if paged, tv.bounds.height > 60 {
            let ph = c.pageHeight(tv)
            let maxY = c.maxOffset(tv)
            let pages = max(1, Int(ceil(maxY / ph + 0.0001)))
            let page = min(Int((bounded * Double(pages)).rounded()), pages - 1)
            tv.setContentOffset(CGPoint(x: 0, y: CGFloat(page) * ph), animated: false)
        } else if !paged {
            let maxY = max(0, tv.contentSize.height - tv.bounds.height)
            tv.setContentOffset(CGPoint(x: 0, y: CGFloat(bounded) * maxY), animated: false)
        }
        c.lastSent = bounded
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

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        weak var textView: UITextView?
        var onTap: () -> Void = {}
        var onEdge: (Int) -> Void = { _ in }
        var progress: Binding<Double>?
        var signature = ""
        var chapterKey = -1
        var primed = false
        var lastSent = -1.0
        var mode: ReadingMode = .scroll
        var animating = false

        // MARK: 分页几何

        func pageHeight(_ tv: UITextView) -> CGFloat {
            max(1, tv.bounds.height - tv.textContainerInset.top - tv.textContainerInset.bottom)
        }

        func maxOffset(_ tv: UITextView) -> CGFloat {
            max(0, tv.contentSize.height - tv.bounds.height)
        }

        /// 当前页码与总页数（1 起）
        func pageInfo(_ tv: UITextView) -> (page: Int, total: Int) {
            let ph = pageHeight(tv)
            let maxY = maxOffset(tv)
            let total = max(1, Int(ceil(maxY / ph + 0.0001)) + 1)
            let page = min(total, Int((tv.contentOffset.y / ph).rounded()) + 1)
            return (page, total)
        }

        // MARK: 手势

        /// 滚动模式下系统自己也要处理竖向拖动，横滑要能和它同时识别，
        /// 否则 pan 一抢，左右滑就永远收不到。
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard let tv = textView, tv.bounds.width > 0, tv.bounds.height > 0 else {
                onTap()
                return
            }
            let x = g.location(in: tv).x
            let w = tv.bounds.width
            if x < w * 0.28 {
                turn(-1)
                return
            }
            if x > w * 0.72 {
                turn(1)
                return
            }
            onTap()
        }

        @objc func handleSwipe(_ g: UISwipeGestureRecognizer) {
            switch g.direction {
            case .left:
                turn(1)
            case .right:
                turn(-1)
            case .up:
                // 滚动模式下上下滑交给系统自己滚，别抢
                if mode.isPaged { turn(1) }
            case .down:
                if mode.isPaged { turn(-1) }
            default:
                break
            }
        }

        // MARK: 翻页

        func turn(_ dir: Int) {
            guard let tv = textView, tv.bounds.height > 0 else { return }
            let ph = self.pageHeight(tv)
            let maxY = maxOffset(tv)
            if maxY <= 0.5 {
                // 这一章一屏就放得下，左右点直接换章
                onEdge(dir)
                return
            }
            let cur = tv.contentOffset.y
            var target = cur + CGFloat(dir) * ph
            if target < -0.5 {
                onEdge(dir)
                return
            }
            if target > maxY + 0.5 {
                if cur >= maxY - 1 {
                    onEdge(dir)
                    return
                }
                target = maxY
            }
            guard abs(target - cur) > 0.5 else { return }
            let to = CGPoint(x: 0, y: target)

            switch mode {
            case .instant:
                tv.setContentOffset(to, animated: false)
            case .scroll:
                // 滚动模式也照翻一屏，只是带缓动，不做整页动画
                UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseInOut]) {
                    tv.contentOffset = to
                }
            case .slide:
                tv.setContentOffset(to, animated: true)
            case .cover:
                coverTransition(tv, to: to, dir: dir)
            }
        }

        /// 覆盖：把旧页截图留在原地，新页从行进方向滑上来盖住它，结束后再撤掉两层截图。
        private func coverTransition(_ tv: UITextView, to: CGPoint, dir: Int) {
            guard !animating, let host = tv.superview else {
                tv.setContentOffset(to, animated: false)
                return
            }
            animating = true

            let frame = tv.frame
            let height = tv.bounds.height

            let old = tv.snapshotView(afterScreenUpdates: false)
            old?.frame = frame
            if let old = old { host.addSubview(old) }

            tv.setContentOffset(to, animated: false)
            tv.layoutIfNeeded()

            guard let fresh = tv.snapshotView(afterScreenUpdates: true) else {
                old?.removeFromSuperview()
                animating = false
                return
            }
            fresh.frame = frame.offsetBy(dx: 0, dy: CGFloat(dir) * height)
            host.addSubview(fresh)

            UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut]) {
                fresh.frame = frame
            } completion: { _ in
                fresh.removeFromSuperview()
                old?.removeFromSuperview()
                self.animating = false
            }
        }

        // MARK: 进度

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
