import Foundation

/// 编码识别：中文 txt 一半以上是 GBK/GB18030，直接当 UTF-8 读会变乱码。
enum TextDecode {
    static let gb18030: String.Encoding? = {
        let raw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(UInt32(CFStringEncodings.GB_18030_2000.rawValue))
        )
        guard raw != 0 else { return nil }
        return String.Encoding(rawValue: raw)
    }()

    static func string(from data: Data) -> String {
        if let s = String(data: data, encoding: .utf8), !s.isEmpty {
            return normalize(s)
        }
        if let gb = gb18030, let s = String(data: data, encoding: gb), !s.isEmpty {
            return normalize(s)
        }
        if let s = String(data: data, encoding: .utf16), !s.isEmpty {
            return normalize(s)
        }
        if let s = String(data: data, encoding: .isoLatin1), !s.isEmpty {
            return normalize(s)
        }
        return ""
    }

    static func normalize(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\r\n", with: "\n")
        t = t.replacingOccurrences(of: "\r", with: "\n")
        t = t.replacingOccurrences(of: "\u{FEFF}", with: "")
        t = t.replacingOccurrences(of: "\u{0000}", with: "")
        return t
    }
}

/// 从文件名里猜书名和作者
enum TitleGuess {
    static func from(fileName: String) -> (title: String, author: String) {
        var name = fileName
        if let dot = name.lastIndex(of: ".") { name = String(name[..<dot]) }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        var author = ""
        // 常见命名：书名 - 作者 / 书名_作者 / 【作者】书名
        for sep in [" - ", "_", "—"] {
            if let r = name.range(of: sep) {
                let left = String(name[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                let right = String(name[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !left.isEmpty && right.count <= 16 && right.count >= 1 {
                    name = left
                    author = right
                    break
                }
            }
        }

        var title = name
        for pair in [("《", "》"), ("【", "】"), ("[", "]")] {
            if title.hasPrefix(pair.0), title.hasSuffix(pair.1), title.count > pair.0.count + pair.1.count {
                title = String(title.dropFirst(pair.0.count).dropLast(pair.1.count))
            }
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = "未命名" }
        return (title, author)
    }
}

/// 把纯文本组装成一本可读的书
enum BookFactory {
    static func make(title: String, author: String, text: String, format: BookFormat) -> Book {
        var t = TextDecode.normalize(text)
        // 去掉开头成片的空行
        while t.hasPrefix("\n") { t.removeFirst() }
        let chapters = Chapterizer.split(t)
        var b = Book(title: title, author: author, format: format)
        b.chapters = chapters
        b.charCount = t.count
        b.addedAt = Date()
        return b
    }
}
