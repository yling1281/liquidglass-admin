import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var library: Library

    /// 一个 sheet 承载两种页面。分开挂两个 .sheet 在同层视图上，
    /// 老系统上只会剩下最后一个生效——这也是「点了没反应」的经典来源之一。
    private enum Route: Int, Identifiable {
        case importer
        case settings
        var id: Int { rawValue }
    }

    @State private var route: Route?
    @State private var activeTag: String?

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 18)

                    if library.notice != nil {
                        noticeBar
                    }

                    if !library.allTags.isEmpty {
                        tagBar
                            .padding(.bottom, 18)
                    }

                    if library.books.isEmpty {
                        emptyState
                            .padding(.horizontal, 20)
                            .padding(.top, 40)
                    } else {
                        LazyVGrid(columns: columns, spacing: 22) {
                            ForEach(library.filtered(tag: activeTag)) { book in
                                NavigationLink(value: book) {
                                    BookCard(book: book)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
            .background(Ink.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Eyebrow(text: "LIBRARY")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        route = .settings
                    } label: {
                        Image(systemName: "textformat.size")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Ink.black)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        route = .importer
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Ink.black)
                    }
                }
            }
            .navigationDestination(for: Book.self) { book in
                BookDetailView(bookID: book.id)
            }
        }
        .sheet(item: $route) { r in
            switch r {
            case .importer:
                ImportSheet(types: ImportKind.book.types) { urls in
                    library.importFiles(urls)
                }
            case .settings:
                ReaderSettingsView()
                    .environmentObject(library)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        // 成功提示 3 秒后自己走；失败的那条留着，等用户自己关
        .task(id: library.notice) {
            guard library.notice != nil, !library.noticeIsError else { return }
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if !library.noticeIsError { library.notice = nil }
        }
    }

    // MARK: 结果提示

    private var noticeBar: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: library.noticeIsError ? "exclamationmark" : "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(library.noticeIsError ? Ink.black : Ink.paper)
                .frame(width: 18, height: 18)
                .background(
                    Circle().fill(library.noticeIsError ? Ink.fill : Ink.black)
                )
                .overlay(
                    Circle().stroke(library.noticeIsError ? Ink.lineStrong : Color.clear, lineWidth: 1)
                )

            Text(library.notice ?? "")
                .font(.system(size: 12))
                .foregroundColor(Ink.black)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button {
                library.notice = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Ink.faint)
                    .padding(.top, 3)
            }
            .buttonStyle(.plain)
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(library.noticeIsError ? Ink.lineStrong : Ink.line, lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text("书架")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(Ink.black)
                Text("\(library.books.count) 本 · 全部在本机 · 自动分章")
                    .font(.system(size: 12))
                    .foregroundColor(Ink.dim)
            }
            Spacer()
        }
    }

    // MARK: 标签

    private var tagBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                TagChip(title: "全部", selected: activeTag == nil) {
                    activeTag = nil
                }
                ForEach(library.allTags, id: \.self) { tag in
                    TagChip(title: tag, selected: activeTag == tag) {
                        activeTag = (activeTag == tag) ? nil : tag
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: 空态

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "NO BOOKS")
            Text("书架上还空着。")
                .font(.system(size: 22, weight: .medium, design: .serif))
                .foregroundColor(Ink.black)
            Text("导入 TXT、Markdown 或 EPUB。中文 TXT 会自动识别 GBK 编码，导入后自动分章。字体文件（ttf / otf）走设置页那个入口。")
                .font(.system(size: 13))
                .foregroundColor(Ink.dim)
                .lineSpacing(5)
            Text("也可以直接在「文件」App 里把书拖进「页」的文件夹。")
                .font(.system(size: 11.5))
                .foregroundColor(Ink.faint)
            Button {
                route = .importer
            } label: {
                HStack(spacing: 6) {
                    Text("选择文件")
                        .font(.system(size: 13, weight: .medium))
                    Image(systemName: "arrow.down")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(Ink.paper)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ink.black))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Ink.line, lineWidth: 1)
        )
    }
}

// MARK: - 卡片

struct BookCard: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Ink.surface)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Ink.line, lineWidth: 1)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Eyebrow(text: book.format.label)
                        Spacer()
                        if book.started {
                            Text("\(Int(book.progress * 100))%")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundColor(Ink.faint)
                        }
                    }
                    Spacer(minLength: 12)
                    Hairline()
                        .padding(.bottom, 10)
                    Text(book.title)
                        .font(.system(size: 17, weight: .medium, design: .serif))
                        .foregroundColor(Ink.black)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !book.author.isEmpty {
                        Text(book.author)
                            .font(.system(size: 10.5))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                            .padding(.top, 5)
                    }
                }
                .padding(14)
            }
            .aspectRatio(0.68, contentMode: .fit)

            HStack(spacing: 6) {
                Text("\(book.chapters.count) 章")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(Ink.faint)
                if let tag = book.tags.first {
                    Text("·")
                        .font(.system(size: 10))
                        .foregroundColor(Ink.faint)
                    Text(tag)
                        .font(.system(size: 10.5))
                        .foregroundColor(Ink.dim)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 标签胶囊

struct TagChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: selected ? .medium : .regular))
                .foregroundColor(selected ? Ink.paper : Ink.dim)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(selected ? Ink.black : Color.clear)
                )
                .overlay(
                    Capsule().stroke(selected ? Color.clear : Ink.line, lineWidth: 1)
                )
        }
        .buttonStyle(PressableStyle())
    }
}
