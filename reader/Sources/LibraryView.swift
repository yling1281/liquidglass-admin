import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var library: Library

    @State private var showBookImporter = false
    @State private var showSettings = false
    @State private var activeTag: String?
    @State private var alertText: String?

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
                        showSettings = true
                    } label: {
                        Image(systemName: "textformat.size")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Ink.black)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showBookImporter = true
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
        .fileImporter(
            isPresented: $showBookImporter,
            allowedContentTypes: importTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                let n = library.importFiles(urls)
                if n == 0 && library.errorMessage == nil {
                    alertText = "没有导入成功，检查一下文件格式。"
                }
            case .failure(let e):
                alertText = e.localizedDescription
            }
        }
        .sheet(isPresented: $showSettings) {
            ReaderSettingsView()
                .environmentObject(library)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .alert("提示", isPresented: Binding(
            get: { alertText != nil || library.errorMessage != nil },
            set: { if !$0 { alertText = nil; library.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {
                alertText = nil
                library.errorMessage = nil
            }
        } message: {
            Text(alertText ?? library.errorMessage ?? "")
        }
    }

    private var importTypes: [UTType] {
        var types: [UTType] = [.plainText, .text]
        for ext in ["epub", "md", "markdown", "ttf", "otf", "ttc"] {
            if let t = UTType(filenameExtension: ext) { types.append(t) }
        }
        return types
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
            Text("导入 TXT、Markdown 或 EPUB。中文 TXT 会自动识别 GBK 编码，导入后自动分章。字体文件（ttf/otf）也走同一个入口。")
                .font(.system(size: 13))
                .foregroundColor(Ink.dim)
                .lineSpacing(5)
            Button {
                showBookImporter = true
            } label: {
                HStack(spacing: 6) {
                    Text("导入文件")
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
