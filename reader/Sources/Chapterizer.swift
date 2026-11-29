import Foundation

/// 自动分章。
/// 先按常见的章节标题切；切不出来（整本没有标题）就按段落均分，保证目录永远有东西可点。
enum Chapterizer {

    private static let patterns: [String] = [
        // 第一章 / 第 12 回 / 第3卷（允许前后空格与全角空格）
        "^[\\t \\u{3000}]*第[0-9０-９一二三四五六七八九十百千万零〇两]{1,10}[章回卷节篇部][^\\n]{0,40}$",
        // Chapter 12 / PART II
        "^[\\t ]*(?i:chapter|part|book)\\s+[0-9ivxlcIVXLC]+[^\\n]{0,40}$",
        // 序章、楔子、尾声这类
        "^[\\t ]*(序章|序言|序幕|楔子|引子|引言|尾声|尾聲|后记|後記|番外|结局|結局|前言|正文|终章|終章)[^\\n]{0,20}$",
        // Markdown 标题
        "^[\\t ]*#{1,3}[ \\t]+[^\\n]{1,60}$"
    ]

    static func split(_ text: String) -> [Chapter] {
        let ns = text as NSString
        guard ns.length > 0 else { return [] }

        var marks: [(loc: Int, title: String)] = []
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p, options: [.anchorsMatchLines]) else { continue }
            re.enumerateMatches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) { m, _, _ in
                guard let m = m else { return }
                let raw = ns.substring(with: m.range)
                let t = clean(raw)
                if !t.isEmpty { marks.append((m.range.location, t)) }
            }
        }

        marks.sort { $0.loc < $1.loc }
        var uniq: [(loc: Int, title: String)] = []
        for m in marks where uniq.last?.loc != m.loc {
            uniq.append(m)
        }

        // 一个标题都没识别出来，走均分
        guard uniq.count >= 2 else { return slices(ns) }

        var result: [Chapter] = []
        let headEnd = uniq[0].loc
        let head = ns.substring(to: headEnd).trimmingCharacters(in: .whitespacesAndNewlines)
        if head.count > 20 {
            result.append(Chapter(index: 0, title: "卷首", start: 0, end: headEnd))
        }

        for (i, m) in uniq.enumerated() {
            let start = (result.isEmpty && i == 0) ? 0 : m.loc
            let end = (i + 1 < uniq.count) ? uniq[i + 1].loc : ns.length
            if end <= start { continue }
            result.append(Chapter(index: result.count, title: m.title, start: start, end: end))
        }

        return result.isEmpty ? slices(ns) : result
    }

    // 拆掉 markdown 的 # 和多余符号
    private static func clean(_ line: String) -> String {
        var t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix("#") {
            t.removeFirst()
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > 40 {
            t = String(t.prefix(40))
        }
        return t
    }

    // 没有标题的txt：按段落切，每段约 2600 字
    private static func slices(_ ns: NSString, size: Int = 2600) -> [Chapter] {
        guard ns.length > 0 else { return [] }
        var result: [Chapter] = []
        var start = 0
        var n = 1
        while start < ns.length {
            var end = min(start + size, ns.length)
            if end < ns.length {
                let winStart = max(start, end - 800)
                let win = NSRange(location: winStart, length: min(800, ns.length - winStart))
                let br = ns.range(of: "\n\n", options: [], range: win)
                if br.location != NSNotFound { end = br.location + br.length }
            }
            if end <= start { break }
            result.append(Chapter(index: result.count, title: "第 \(n) 节", start: start, end: end))
            start = end
            n += 1
            if n > 20000 { break }
        }
        return result
    }
}
