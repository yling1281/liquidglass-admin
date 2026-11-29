import SwiftUI
import UIKit

struct BookDetailView: View {
    let bookID: UUID

    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss

    @State private var tagInput = ""
    @State private var goReader = false
    @State private var pendingChapter: Int?
    @State private var confirmDelete = false
    @State private var showCoverPicker = false

    private var book: Book? { library.book(id: bookID) }

    var body: some View {
        Group {
            if let book = book {
                content(book)
            } else {
                Text("这本书已经不在了")
                    .font(.system(size: 14))
                    .foregroundColor(Ink.dim)
            }
        }
        .background(Ink.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showCoverPicker = true
                    } label: {
                        Label("换封面", systemImage: "photo")
                    }
                    if book?.coverName != nil {
                        Button(role: .destructive) {
                            library.removeCover(for: bookID)
                        } label: {
                            Label("恢复默认封面", systemImage: "arrow.uturn.backward")
                        }
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("删除这本书", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Ink.black)
                }
            }
        }
        .confirmationDialog("删除后正文和进度都会清掉", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let b = book {
                    library.delete(b)
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        }
        .sheet(isPresented: $showCoverPicker) {
            CoverPickerSheet { image in
                if let image = image {
                    library.setCover(image, for: bookID)
                }
            }
        }
        .navigationDestination(isPresented: $goReader) {
            ReaderView(bookID: bookID, startChapter: pendingChapter)
        }
    }

    @ViewBuilder
    private func content(_ book: Book) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                cover(book)

                statRow(book)

                tagSection(book)

                chapterSection(book)

                Button {
                    pendingChapter = nil
                    goReader = true
                } label: {
                    HStack {
                        Text(book.started ? "继续阅读" : "开始阅读")
                            .font(.system(size: 15, weight: .medium))
                        Spacer()
                        Text(book.chapterTitle)
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundColor(Ink.paper.opacity(0.6))
                            .lineLimit(1)
                    }
                    .foregroundColor(Ink.paper)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.black))
                }
                .buttonStyle(PressableStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 44)
        }
    }

    // MARK: 封面

    private func cover(_ book: Book) -> some View {
        Button {
            showCoverPicker = true
        } label: {
            BookCoverArt(
                book: book,
                image: library.coverImage(book),
                cornerRadius: 16,
                titleSize: 26
            )
            .frame(height: 280)
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 5) {
                    Image(systemName: "photo")
                        .font(.system(size: 9, weight: .semibold))
                    Text(book.coverName == nil ? "换封面" : "换一张")
                        .font(.system(size: 10))
                }
                .foregroundColor(book.coverName == nil ? Ink.dim : Color.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(book.coverName == nil ? Ink.fill : Color.black.opacity(0.45))
                )
                .padding(12)
            }
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: 元信息

    private func statRow(_ book: Book) -> some View {
        HStack(spacing: 0) {
            stat("章节", "\(book.chapters.count)")
            VHairline().frame(height: 26)
            stat("字数", "\(book.charCount)")
            VHairline().frame(height: 26)
            stat("进度", "\(Int(book.progress * 100))%")
        }
        .padding(.vertical, 4)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundColor(Ink.dim)
            Text(value)
                .font(.system(size: 17, weight: .medium, design: .monospaced))
                .foregroundColor(Ink.black)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
    }

    // MARK: 标签

    private func tagSection(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "TAGS")
            if book.tags.isEmpty {
                Text("还没有标签。分类由你自己来定，比如「在读」「技术」「睡前」。")
                    .font(.system(size: 12.5))
                    .foregroundColor(Ink.dim)
                    .lineSpacing(4)
            }
            FlowTags(tags: book.tags) { tag in
                library.removeTag(tag, from: book)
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
                Button(action: { commitTag(book) }) {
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
                .disabled(tagInput.isEmpty)
            }
        }
    }

    private func commitTag(_ book: Book) {
        library.addTag(tagInput, to: book)
        tagInput = ""
    }

    // MARK: 目录

    private func chapterSection(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Eyebrow(text: "CONTENTS")
                Spacer()
                Eyebrow(text: "\(book.chapters.count)")
            }
            .padding(.bottom, 4)

            // 章节多的时候只列前面一段，避免首屏卡
            let shown = Array(book.chapters.prefix(40))
            ForEach(shown) { chapter in
                Button {
                    pendingChapter = chapter.index
                    goReader = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(String(format: "%02d", chapter.index + 1))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(Ink.faint)
                            .frame(width: 22, alignment: .leading)
                        Text(chapter.title)
                            .font(.system(size: 14, design: .serif))
                            .foregroundColor(Ink.black)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        if chapter.index == book.chapterIndex && book.started {
                            Circle().fill(Ink.black).frame(width: 4, height: 4)
                        }
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline()
            }
            if book.chapters.count > shown.count {
                Text("还有 \(book.chapters.count - shown.count) 章，进阅读页用目录看全部")
                    .font(.system(size: 11))
                    .foregroundColor(Ink.dim)
                    .padding(.top, 12)
            }
        }
    }
}

// 简单的流式标签布局
struct FlowTags: View {
    let tags: [String]
    let onRemove: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !tags.isEmpty {
                HStack(spacing: 8) {
                    ForEach(tags.prefix(3), id: \.self) { tag in
                        HStack(spacing: 5) {
                            Text(tag)
                                .font(.system(size: 12))
                                .foregroundColor(Ink.black)
                            Button {
                                onRemove(tag)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(Ink.dim)
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().stroke(Ink.line, lineWidth: 1))
                    }
                }
                if tags.count > 3 {
                    Text("+\(tags.count - 3)")
                        .font(.system(size: 11))
                        .foregroundColor(Ink.dim)
                }
            }
        }
    }
}
