import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 书库：books + 用户标签 + 阅读设置。全部落在 Documents 里，离线可用。
final class Library: ObservableObject {
    static let shared = Library()

    @Published var books: [Book] = []
    @Published var customFamilies: [String] = []
    /// 导入结果：一句话给界面看。成功会自动消失，失败留着等用户关掉。
    @Published var notice: String?
    @Published var noticeIsError = false
    @Published var busy = false

    @Published var settings = ReaderSettings() {
        didSet { saveSettings() }
    }

    private var cache: [UUID: String] = [:]
    private var coverCache: [UUID: UIImage] = [:]
    /// 从「文件」App 分享 / 用「页」打开进来的文件，可能比 load() 还早到
    private var queue: [URL] = []
    private(set) var didLoad = false

    // MARK: 路径

    static var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var booksDir: URL { docs.appendingPathComponent("Books", isDirectory: true) }
    static var coversDir: URL { docs.appendingPathComponent("Covers", isDirectory: true) }
    private static var metaURL: URL { docs.appendingPathComponent("library.json") }
    private static var settingsURL: URL { docs.appendingPathComponent("settings.json") }
    /// 上一次读的那本，用来在书架顶部做「继续阅读」
    private static let lastOpenedKey = "reader.lastOpenedBook"

    @Published var lastOpenedID: UUID? {
        didSet {
            UserDefaults.standard.set(lastOpenedID?.uuidString, forKey: Library.lastOpenedKey)
        }
    }

    private struct Snapshot: Codable {
        var books: [Book]
        var customFamilies: [String]
    }

    // MARK: 读盘 / 落盘

    func load() {
        try? FileManager.default.createDirectory(at: Library.booksDir, withIntermediateDirectories: true)
        FontLibrary.registerAll()

        if let d = try? Data(contentsOf: Library.settingsURL),
           let s = try? JSONDecoder().decode(ReaderSettings.self, from: d) {
            settings = s
        }
        if let d = try? Data(contentsOf: Library.metaURL),
           let snap = try? JSONDecoder().decode(Snapshot.self, from: d) {
            books = snap.books.sorted { $0.addedAt > $1.addedAt }
            customFamilies = snap.customFamilies
        }
        if books.isEmpty {
            seedSamples()
            save()
        }
        if let s = UserDefaults.standard.string(forKey: Library.lastOpenedKey),
           let id = UUID(uuidString: s),
           books.contains(where: { $0.id == id }) {
            lastOpenedID = id
        }
        didLoad = true
        flushQueue()
    }

    /// 外部送进来的文件先排队：冷启动时 load() 还没跑，直接导入会被随后的读盘覆盖掉。
    func enqueueFiles(_ urls: [URL]) {
        queue.append(contentsOf: urls)
        flushQueue()
    }

    private func flushQueue() {
        guard didLoad, !queue.isEmpty else { return }
        let urls = queue
        queue.removeAll()
        importFiles(urls)
    }

    func save() {
        let snap = Snapshot(books: books, customFamilies: customFamilies)
        let enc = JSONEncoder()
        enc.outputFormatting = []
        if let d = try? enc.encode(snap) {
            try? d.write(to: Library.metaURL, options: .atomic)
        }
    }

    private func saveSettings() {
        if let d = try? JSONEncoder().encode(settings) {
            try? d.write(to: Library.settingsURL, options: .atomic)
        }
    }

    // MARK: 导入

    @discardableResult
    func importFiles(_ urls: [URL]) -> Int {
        busy = true
        defer { busy = false }
        var added = 0
        var books = 0
        var fonts = 0
        var failures: [String] = []

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            // 选择器 asCopy 出来的临时副本，处理完就删，别一直占着
            defer { cleanupCopy(url) }

            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                failures.append("\(url.lastPathComponent)：是个文件夹，选单个文件")
                continue
            }

            let ext = url.pathExtension.lowercased()
            if FontLibrary.fontExtensions.contains(ext) {
                do {
                    let family = try FontLibrary.importFont(from: url)
                    if !customFamilies.contains(family) { customFamilies.append(family) }
                    added += 1
                    fonts += 1
                } catch {
                    failures.append("\(url.lastPathComponent)：字体读不进来，换个 ttf / otf 试试")
                }
                continue
            }

            do {
                let data = try Data(contentsOf: url)
                guard !data.isEmpty else {
                    failures.append("\(url.lastPathComponent)：是个空文件")
                    continue
                }
                let guess = TitleGuess.from(fileName: url.lastPathComponent)
                var book: Book
                let text: String

                if ext == "epub" {
                    let res = try EpubImporter.parse(data: data)
                    let trimmed = res.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else {
                        failures.append("\(url.lastPathComponent)：EPUB 里没读到正文（可能是纯图片版或带加密）")
                        continue
                    }
                    text = res.text
                    book = BookFactory.make(
                        title: res.title.isEmpty ? guess.title : res.title,
                        author: res.author.isEmpty ? guess.author : res.author,
                        text: text,
                        format: .epub
                    )
                    // EPUB 的 spine 就是天然章节，优先用它的边界
                    if res.spineMarks.count >= 2 {
                        let total = (text as NSString).length
                        var chapters: [Chapter] = []
                        for (i, m) in res.spineMarks.enumerated() {
                            let end = (i + 1 < res.spineMarks.count) ? res.spineMarks[i + 1].offset : total
                            guard end > m.offset else { continue }
                            chapters.append(Chapter(index: chapters.count, title: m.title, start: m.offset, end: end))
                        }
                        if chapters.count >= 2 { book.chapters = chapters }
                    }
                } else {
                    // 扩展名不认识也照读 —— 很多 TXT 存成 .text / .dat / 干脆没后缀
                    let decoded = TextDecode.string(from: data)
                    guard !decoded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        failures.append("\(url.lastPathComponent)：没有可读文字，可能不是文本文件")
                        continue
                    }
                    let ctrl = decoded.unicodeScalars.prefix(4000).filter { $0.value == 0 || $0.value < 9 }.count
                    guard ctrl <= 8 else {
                        failures.append("\(url.lastPathComponent)：读出来是乱码，多半不是 TXT / MD")
                        continue
                    }
                    text = decoded
                    book = BookFactory.make(
                        title: guess.title,
                        author: guess.author,
                        text: text,
                        format: ext == "md" ? .markdown : .txt
                    )
                }

                store(book, text: text)
                added += 1
                books += 1
            } catch {
                failures.append("\(url.lastPathComponent)：打不开，文件可能损坏或格式不支持")
            }
        }

        if added > 0 { save() }
        report(books: books, fonts: fonts, failures: failures)
        return added
    }

    private func store(_ book: Book, text: String) {
        // 首次导入时 Books 目录可能还没建好（onOpenURL 会在 load() 之前到）
        try? FileManager.default.createDirectory(at: Library.booksDir, withIntermediateDirectories: true)
        let url = Library.booksDir.appendingPathComponent(book.fileName)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        cache[book.id] = text
        books.insert(book, at: 0)
    }

    // MARK: 导入收尾

    /// 选择器 asCopy 出来的临时副本，处理完就删
    private func cleanupCopy(_ url: URL) {
        guard url.path.hasPrefix(NSTemporaryDirectory()) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func report(books: Int, fonts: Int, failures: [String]) {
        var parts: [String] = []
        if books > 0 { parts.append("\(books) 本书") }
        if fonts > 0 { parts.append("\(fonts) 个字体") }

        if failures.isEmpty {
            noticeIsError = false
            notice = parts.isEmpty ? nil : ("已导入 " + parts.joined(separator: "、"))
        } else {
            noticeIsError = true
            let head = parts.isEmpty
                ? "这 \(failures.count) 个文件没进来："
                : ("已导入 " + parts.joined(separator: "、") + "，另外 \(failures.count) 个没进来：")
            notice = ([head] + failures).joined(separator: "\n")
        }
    }

    // MARK: 读正文

    func text(for book: Book) -> String {
        if let t = cache[book.id] { return t }
        let url = Library.booksDir.appendingPathComponent(book.fileName)
        let t = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        cache[book.id] = t
        return t
    }

    func chapterText(_ book: Book, _ index: Int) -> String {
        guard book.chapters.indices.contains(index) else { return "" }
        let chapter = book.chapters[index]
        let ns = text(for: book) as NSString
        let s = min(max(chapter.start, 0), ns.length)
        let e = min(max(chapter.end, s), ns.length)
        guard e > s else { return "" }
        return ns.substring(with: NSRange(location: s, length: e - s))
    }

    // MARK: 修改

    func delete(_ book: Book) {
        let url = Library.booksDir.appendingPathComponent(book.fileName)
        try? FileManager.default.removeItem(at: url)
        if let c = coverURL(book) { try? FileManager.default.removeItem(at: c) }
        cache.removeValue(forKey: book.id)
        books.removeAll { $0.id == book.id }
        if lastOpenedID == book.id { lastOpenedID = books.first?.id }
        save()
    }

    // MARK: 封面

    func coverURL(_ book: Book) -> URL? {
        guard let name = book.coverName, !name.isEmpty else { return nil }
        let url = Library.coversDir.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func coverImage(_ book: Book) -> UIImage? {
        if let cached = coverCache[book.id] { return cached }
        guard let url = coverURL(book), let img = UIImage(contentsOfFile: url.path) else { return nil }
        let scaled = img.preparingThumbnail(of: CGSize(width: 480, height: 720)) ?? img
        coverCache[book.id] = scaled
        return scaled
    }

    /// 存封面：等比裁成 2:3，长边不超过 900，JPEG 0.82，一张几十 KB。
    @discardableResult
    func setCover(_ image: UIImage, for bookID: UUID) -> Bool {
        guard let i = books.firstIndex(where: { $0.id == bookID }) else { return false }
        try? FileManager.default.createDirectory(at: Library.coversDir, withIntermediateDirectories: true)

        let target = CGSize(width: 720, height: 1080)
        let scale = max(target.width / image.size.width, target.height / image.size.height)
        let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let origin = CGPoint(x: (target.width - drawSize.width) / 2,
                             y: (target.height - drawSize.height) / 2)

        let renderer = UIGraphicsImageRenderer(size: target)
        let out = renderer.image { _ in
            image.draw(in: CGRect(origin: origin, size: drawSize))
        }
        guard let data = out.jpegData(compressionQuality: 0.82) else { return false }

        let name = "\(bookID.uuidString).jpg"
        let url = Library.coversDir.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return false
        }
        if let old = books[i].coverName, old != name {
            try? FileManager.default.removeItem(at: Library.coversDir.appendingPathComponent(old))
        }
        books[i].coverName = name
        coverCache[bookID] = out.preparingThumbnail(of: CGSize(width: 480, height: 720)) ?? out
        save()
        return true
    }

    func removeCover(for bookID: UUID) {
        guard let i = books.firstIndex(where: { $0.id == bookID }) else { return }
        if let name = books[i].coverName {
            try? FileManager.default.removeItem(at: Library.coversDir.appendingPathComponent(name))
        }
        books[i].coverName = nil
        coverCache.removeValue(forKey: bookID)
        save()
    }

    // MARK: 记忆

    func markOpened(_ bookID: UUID) {
        lastOpenedID = bookID
    }

    /// 上次读的那本（已删除或从未读过的返回 nil）
    var continueBook: Book? {
        guard let id = lastOpenedID, let b = books.first(where: { $0.id == id }) else { return nil }
        return b
    }

    func saveProgress(bookID: UUID, chapterIndex: Int, chapterProgress: Double) {
        guard let i = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[i].chapterIndex = chapterIndex
        books[i].chapterProgress = chapterProgress
        books[i].lastReadAt = Date()
        save()
    }

    func addTag(_ tag: String, to book: Book) {
        let t = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = books.firstIndex(where: { $0.id == book.id }) else { return }
        if !books[i].tags.contains(t) { books[i].tags.append(t) }
        save()
    }

    func removeTag(_ tag: String, from book: Book) {
        guard let i = books.firstIndex(where: { $0.id == book.id }) else { return }
        books[i].tags.removeAll { $0 == tag }
        save()
    }

    func book(id: UUID) -> Book? {
        books.first { $0.id == id }
    }

    // MARK: 派生

    var allTags: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for b in books {
            for t in b.tags where !seen.contains(t) {
                seen.insert(t)
                out.append(t)
            }
        }
        return out.sorted()
    }

    func filtered(tag: String?) -> [Book] {
        let sorted = books.sorted { a, b in
            (a.lastReadAt ?? a.addedAt) > (b.lastReadAt ?? b.addedAt)
        }
        guard let tag = tag else { return sorted }
        return sorted.filter { $0.tags.contains(tag) }
    }

    // MARK: 示例书

    private func seedSamples() {
        let text = """
        # 陋室铭

        山不在高，有仙则名。水不在深，有龙则灵。斯是陋室，惟吾德馨。苔痕上阶绿，草色入帘青。谈笑有鸿儒，往来无白丁。可以调素琴，阅金经。无丝竹之乱耳，无案牍之劳形。南阳诸葛庐，西蜀子云亭。孔子云：何陋之有？

        # 爱莲说

        水陆草木之花，可爱者甚蕃。晋陶渊明独爱菊。自李唐来，世人甚爱牡丹。予独爱莲之出淤泥而不染，濯清涟而不妖，中通外直，不蔓不枝，香远益清，亭亭净植，可远观而不可亵玩焉。

        予谓菊，花之隐逸者也；牡丹，花之富贵者也；莲，花之君子者也。噫！菊之爱，陶后鲜有闻。莲之爱，同予者何人？牡丹之爱，宜乎众矣。
        """

        var book = BookFactory.make(title: "古文两篇", author: "刘禹锡 · 周敦颐", text: text, format: .txt)
        book.tags = ["古文"]
        store(book, text: text)
    }
}
