import Foundation

enum EpubFailure: Error {
    case invalid
    case empty
}

struct EpubResult {
    var title: String
    var author: String
    var text: String
    var spineMarks: [(offset: Int, title: String)]
}

/// EPUB 解析：container.xml → OPF → manifest/spine → 逐个 XHTML 转纯文本。
/// 只用正则读 XML（这几处结构极其固定，比引一个 XML 解析器更省事也更稳）。
enum EpubImporter {

    static func parse(data: Data) throws -> EpubResult {
        guard let zip = try? ZipArchive(data: data) else { throw EpubFailure.invalid }

        guard let container = zip.text("META-INF/container.xml"),
              let rootPath = firstMatch("full-path\\s*=\\s*\"([^\"]+)\"", in: container)?.first
        else { throw ZipFailure.badArchive }

        let opfPath = rootPath.hasPrefix("/") ? String(rootPath.dropFirst()) : rootPath
        guard let opf = zip.text(opfPath) else { throw EpubFailure.invalid }
        let baseDir = opfPath.contains("/")
            ? String(opfPath[..<opfPath.lastIndex(of: "/")!])
            : ""

        let rawTitle = firstTagText("dc:title", in: opf) ?? firstTagText("title", in: opf) ?? ""
        let creator = firstTagText("dc:creator", in: opf) ?? ""

        // manifest: id -> href
        var manifest: [String: String] = [:]
        for tag in allTags("item", in: opf) {
            guard let id = attr(tag, "id"), let href = attr(tag, "href") else { continue }
            manifest[id] = href
        }

        var full = ""
        var marks: [(offset: Int, title: String)] = []

        for tag in allTags("itemref", in: opf) {
            guard let idref = attr(tag, "idref"), let href = manifest[idref] else { continue }
            if !href.lowercased().hasSuffix(".xhtml") &&
               !href.lowercased().hasSuffix(".html") &&
               !href.lowercased().hasSuffix(".htm") { continue }

            let path = resolve(href, base: baseDir)
            guard let raw = zip.text(path) else { continue }
            let body = plainText(raw)
            if body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }

            let name = chapterName(html: raw, index: marks.count + 1)
            if !full.isEmpty { full += "\n\n" }
            marks.append((offset: full.utf16.count, title: name))
            full += body
        }

        guard !full.isEmpty else { throw EpubFailure.empty }

        return EpubResult(
            title: rawTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            author: creator.trimmingCharacters(in: .whitespacesAndNewlines),
            text: full,
            spineMarks: marks
        )
    }

    // MARK: - HTML → 纯文本

    static func plainText(_ html: String) -> String {
        var s = html
        s = replacing(s, "(?is)<head[^>]*>.*?</head>", "")
        s = replacing(s, "(?is)<(script|style)[^>]*>.*?</(script|style)>", "")
        s = replacing(s, "(?i)<br\\s*/?>", "\n")
        s = replacing(s, "(?i)</(p|div|section|article|li|tr|blockquote|h1|h2|h3|h4|h5|h6|figcaption)>", "\n\n")
        s = replacing(s, "(?is)<[^>]+>", "")
        s = decodeEntities(s)
        s = replacing(s, "[ \\t\\u{3000}]+", " ")
        s = replacing(s, "\\n[ \\t\\u{3000}]+", "\n")
        s = replacing(s, "[ \\t\\u{3000}]+\\n", "\n")
        s = replacing(s, "\\n{3,}", "\n\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func chapterName(html: String, index: Int) -> String {
        for tag in ["h1", "h2", "h3", "h4", "title"] {
            if let t = firstTagText(tag, in: html) {
                let clean = plainText(t).trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty && clean.count <= 60 { return clean }
            }
        }
        return "第 \(index) 节"
    }

    private static func decodeEntities(_ s: String) -> String {
        let map: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&apos;": "'", "&mdash;": "—", "&ndash;": "–",
            "&hellip;": "…", "&ldquo;": "“", "&rdquo;": "”",
            "&lsquo;": "‘", "&rsquo;": "’", "&middot;": "·"
        ]
        var t = s
        for (k, v) in map { t = t.replacingOccurrences(of: k, with: v) }

        // 数字实体 &#123; / &#x1F600;
        if let re = try? NSRegularExpression(pattern: "&#(x?)([0-9A-Fa-f]+);", options: []) {
            let ns = t as NSString
            var out = ""
            var last = 0
            re.enumerateMatches(in: t, options: [], range: NSRange(location: 0, length: ns.length)) { m, _, _ in
                guard let m = m else { return }
                let hexFlag = ns.substring(with: m.range(at: 1))
                let num = ns.substring(with: m.range(at: 2))
                let value = UInt32(num, radix: hexFlag.isEmpty ? 10 : 16)
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                if let v = value, let scalar = Unicode.Scalar(v) {
                    out += String(Character(scalar))
                }
                last = m.range.location + m.range.length
            }
            if last < ns.length {
                out += ns.substring(with: NSRange(location: last, length: ns.length - last))
            }
            t = out
        }
        return t
    }

    // MARK: - 路径

    static func resolve(_ href: String, base: String) -> String {
        var h = href
        if let decoded = h.removingPercentEncoding { h = decoded }
        if let hash = h.firstIndex(of: "#") { h = String(h[..<hash]) }
        if h.hasPrefix("/") { return String(h.dropFirst()) }

        var parts = base.isEmpty ? [String]() : base.split(separator: "/").map(String.init)
        for seg in h.split(separator: "/").map(String.init) {
            if seg == "." { continue }
            if seg == ".." {
                if !parts.isEmpty { parts.removeLast() }
                continue
            }
            parts.append(seg)
        }
        return parts.joined(separator: "/")
    }

    // MARK: - 轻量正则工具

    private static func replacing(_ s: String, _ pattern: String, _ template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return s }
        let range = NSRange(location: 0, length: (s as NSString).length)
        return re.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: template)
    }

    private static func firstMatch(_ pattern: String, in s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String] = []
        for i in 1..<m.numberOfRanges {
            let r = m.range(at: i)
            groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return groups
    }

    static func allTags(_ name: String, in s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "<\(name)\\b[^>]*>", options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        var out: [String] = []
        re.enumerateMatches(in: s, options: [], range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            if let m = m { out.append(ns.substring(with: m.range)) }
        }
        return out
    }

    static func attr(_ tag: String, _ name: String) -> String? {
        let groups = firstMatch("\\b\(name)\\s*=\\s*\"([^\"]*)\"", in: tag)
        return groups?.first
    }

    static func firstTagText(_ name: String, in s: String) -> String? {
        let escaped = name.replacingOccurrences(of: ":", with: "\\:")
        guard let re = try? NSRegularExpression(
            pattern: "<\(escaped)\\b[^>]*>(.*?)</\(escaped)>",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
}
