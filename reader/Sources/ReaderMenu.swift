import SwiftUI
import UIKit

/// 阅读页右上角「•••」打开的二级菜单。
/// 原来书籍详情页承担的事（信息、封面、标签、删除）都收到这里，
/// 书架点一本书就直接进正文，中间不再有那一页。
struct ReaderMenuView: View {
    let bookID: UUID
    /// 书被删掉之后交给外面处理（退回书架）
    var onDeleted: () -> Void

    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss

    @State private var tagInput = ""
    @State private var showCover = false
    @State private var confirmDelete = false

    private var book: Book? { library.book(id: bookID) }

    var body: some View {
        VStack(spacing: 0) {
            if let book = book {
                titleBar
                Hairline()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header(book)

                        section("封面")
                        row(title: "换封面", icon: "photo") {
                            showCover = true
                        }
                        if book.coverName != nil {
                            Hairline().padding(.leading, 20)
                            row(title: "恢复默认封面", icon: "arrow.uturn.backward") {
                                library.removeCover(for: bookID)
                            }
                        }

                        section("标签")
                        tagBlock(book)

                        Hairline()
                            .padding(.top, 24)
                        row(title: "删除这本书", icon: "trash", destructive: true) {
                            confirmDelete = true
                        }
                    }
                    .padding(.bottom, 34)
                }
            } else {
                Text("这本书已经不在了")
                    .font(.system(size: 13))
                    .foregroundColor(Ink.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Ink.paper)
        .sheet(isPresented: $showCover) {
            CoverPickerSheet { image in
                if let image = image {
                    library.setCover(image, for: bookID)
                }
            }
        }
        .confirmationDialog("删除后正文、标签和阅读进度都会清掉", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                guard let b = book else { return }
                library.delete(b)
                dismiss()
                onDeleted()
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: 顶部

    private var titleBar: some View {
        HStack {
            Eyebrow(text: "BOOK")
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
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: 书的样子

    private func header(_ book: Book) -> some View {
        HStack(alignment: .top, spacing: 14) {
            BookCoverArt(
                book: book,
                image: library.coverImage(book),
                cornerRadius: 8,
                titleSize: 9,
                showsMeta: false,
                inset: 5
            )
            .frame(width: 46, height: 66)

            VStack(alignment: .leading, spacing: 7) {
                Text(book.title)
                    .font(.system(size: 17, weight: .medium, design: .serif))
                    .foregroundColor(Ink.black)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if !book.author.isEmpty {
                    Text(book.author)
                        .font(.system(size: 11.5))
                        .foregroundColor(Ink.dim)
                        .lineLimit(1)
                }

                Text("\(book.chapters.count) 章 · \(book.charCount) 字 · 已读 \(Int(book.progress * 100))%")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(Ink.faint)
                    .lineLimit(1)
            }
            .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 22)
    }

    // MARK: 分组标题

    private func section(_ title: String) -> some View {
        VStack(spacing: 0) {
            Hairline()
            Eyebrow(text: title)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 8)
        }
    }

    // MARK: 普通条目

    private func row(title: String, icon: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(destructive ? Ink.black : Ink.dim)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13.5))
                    .foregroundColor(Ink.black)
                Spacer(minLength: 0)
                if !destructive {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Ink.faint)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 标签

    private func tagBlock(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if book.tags.isEmpty {
                Text("还没有标签。分类由你自己定，比如「在读」「技术」「睡前」。")
                    .font(.system(size: 12))
                    .foregroundColor(Ink.dim)
                    .lineSpacing(4)
                    .padding(.horizontal, 20)
            } else {
                TagWrap(spacing: 8) {
                    ForEach(book.tags, id: \.self) { tag in
                        HStack(spacing: 6) {
                            Text(tag)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.black)
                            Button {
                                library.removeTag(tag, from: book)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(Ink.faint)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().stroke(Ink.line, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 20)
            }

            HStack(spacing: 8) {
                TextField("新标签", text: $tagInput)
                    .font(.system(size: 13))
                    .foregroundColor(Ink.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Ink.line, lineWidth: 1)
                    )
                    .submitLabel(.done)
                    .onSubmit { commitTag(book) }

                Button {
                    commitTag(book)
                } label: {
                    Text("加上")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(tagInput.isEmpty ? Ink.faint : Ink.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Ink.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(tagInput.isEmpty)
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 6)
    }

    private func commitTag(_ book: Book) {
        library.addTag(tagInput, to: book)
        tagInput = ""
    }
}

/// 会自己换行的标签排布（iOS 16 的 Layout）。标签一多也不会挤成一条。
struct TagWrap: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > maxW {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
