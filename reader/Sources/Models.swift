import Foundation
import SwiftUI

// MARK: - 章节

struct Chapter: Codable, Identifiable, Hashable {
    var id: Int { index }
    var index: Int
    var title: String
    var start: Int   // UTF-16 偏移，指向全文 NSString
    var end: Int
}

// MARK: - 书籍

enum BookFormat: String, Codable {
    case txt
    case markdown
    case epub

    var label: String {
        switch self {
        case .txt: return "TXT"
        case .markdown: return "MD"
        case .epub: return "EPUB"
        }
    }
}

struct Book: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var author: String = ""
    var format: BookFormat = .txt
    var tags: [String] = []
    var chapters: [Chapter] = []
    var charCount: Int = 0
    var addedAt: Date = Date()
    var lastReadAt: Date?
    var chapterIndex: Int = 0
    var chapterProgress: Double = 0
    /// 自定义封面图在 Documents/Covers 里的文件名；nil 表示用排版生成的默认封面
    var coverName: String? = nil

    var fileName: String { "\(id.uuidString).txt" }

    /// 全书进度 0…1
    var progress: Double {
        guard !chapters.isEmpty else { return 0 }
        let done = Double(chapterIndex) + min(max(chapterProgress, 0), 1)
        return min(max(done / Double(chapters.count), 0), 1)
    }

    var chapterTitle: String {
        guard chapters.indices.contains(chapterIndex) else { return "" }
        return chapters[chapterIndex].title
    }

    var started: Bool { chapterIndex > 0 || chapterProgress > 0.001 }
}

// MARK: - 外观

enum Appearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "白天"
        case .dark: return "夜间"
        }
    }

    /// 交给 SwiftUI 的 preferredColorScheme；nil 表示跟随系统
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - 阅读方式

/// 翻页方式。滚动是连续的，其余三种按整屏分页。
enum ReadingMode: String, Codable, CaseIterable, Identifiable {
    case scroll, slide, cover, instant

    var id: String { rawValue }
    var isPaged: Bool { self != .scroll }

    var name: String {
        switch self {
        case .scroll: return "滚动"
        case .slide: return "平移"
        case .cover: return "覆盖"
        case .instant: return "无动画"
        }
    }

    var detail: String {
        switch self {
        case .scroll: return "上下连续滑动，不分页"
        case .slide: return "整页上下平移，带缓动"
        case .cover: return "新页从下方盖住上一页"
        case .instant: return "点一下就换页，不带动画"
        }
    }

    var glyph: String {
        switch self {
        case .scroll: return "arrow.up.and.down"
        case .slide: return "rectangle.portrait.and.arrow.up"
        case .cover: return "square.on.square"
        case .instant: return "bolt"
        }
    }
}

// MARK: - 阅读设置

struct ReaderSettings: Codable, Equatable {
    var fontKey: String = "serif"        // system / serif / family:<familyName>
    var fontSize: Double = 18
    var lineHeight: Double = 1.75        // 行距倍数
    var paragraphSpacing: Double = 12
    var margin: Double = 22
    var indent: Bool = true
    var backgroundKey: String = "auto"
    var appearance: Appearance = .system
    var readingMode: ReadingMode = .scroll

    // 新版本加了字段也不至于把旧设置读崩
    init() {}

    enum CodingKeys: String, CodingKey {
        case fontKey, fontSize, lineHeight, paragraphSpacing, margin, indent, backgroundKey, appearance, readingMode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ReaderSettings()
        fontKey = (try? c.decode(String.self, forKey: .fontKey)) ?? d.fontKey
        fontSize = (try? c.decode(Double.self, forKey: .fontSize)) ?? d.fontSize
        lineHeight = (try? c.decode(Double.self, forKey: .lineHeight)) ?? d.lineHeight
        paragraphSpacing = (try? c.decode(Double.self, forKey: .paragraphSpacing)) ?? d.paragraphSpacing
        margin = (try? c.decode(Double.self, forKey: .margin)) ?? d.margin
        indent = (try? c.decode(Bool.self, forKey: .indent)) ?? d.indent
        backgroundKey = (try? c.decode(String.self, forKey: .backgroundKey)) ?? d.backgroundKey
        appearance = (try? c.decode(Appearance.self, forKey: .appearance)) ?? d.appearance
        readingMode = (try? c.decode(ReadingMode.self, forKey: .readingMode)) ?? d.readingMode
    }

    var background: ReaderBackground {
        ReaderBackground(rawValue: backgroundKey) ?? .auto
    }
}

// MARK: - 阅读背景

enum ReaderBackground: String, CaseIterable, Identifiable {
    case auto, paper, mist, fog, slate, ink

    var id: String { rawValue }

    var name: String {
        switch self {
        case .auto: return "跟随主题"
        case .paper: return "纸白"
        case .mist: return "米白"
        case .fog: return "浅灰"
        case .slate: return "深灰"
        case .ink: return "墨黑"
        }
    }

    /// 预览用的纯色
    var previewHex: String {
        switch self {
        case .auto: return "#FFFFFF"
        case .paper: return "#FFFFFF"
        case .mist: return "#F5F4F0"
        case .fog: return "#E8E8E4"
        case .slate: return "#1C1C1E"
        case .ink: return "#000000"
        }
    }

    var color: Color {
        switch self {
        case .auto:
            return Ink.dyn("#FFFFFF", "#0A0A0A")
        case .paper:
            return Color(hex: "#FFFFFF")
        case .mist:
            return Color(hex: "#F5F4F0")
        case .fog:
            return Color(hex: "#E8E8E4")
        case .slate:
            return Color(hex: "#1C1C1E")
        case .ink:
            return Color(hex: "#000000")
        }
    }

    var textColor: Color {
        switch self {
        case .auto:
            return Ink.dyn("#141414", "#EDEDED")
        case .paper, .mist, .fog:
            return Color(hex: "#141414")
        case .slate, .ink:
            return Color(hex: "#EDEDED")
        }
    }

    var secondaryColor: Color {
        switch self {
        case .auto:
            return Ink.dyn("#8A8A87", "#8C8C8C")
        case .paper, .mist, .fog:
            return Color(hex: "#8A8A87")
        case .slate, .ink:
            return Color(hex: "#8C8C8C")
        }
    }

    var uiColor: UIColor {
        switch self {
        case .auto:
            return UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: "#0A0A0A") : UIColor(hex: "#FFFFFF") }
        case .paper:
            return UIColor(hex: "#FFFFFF")
        case .mist:
            return UIColor(hex: "#F5F4F0")
        case .fog:
            return UIColor(hex: "#E8E8E4")
        case .slate:
            return UIColor(hex: "#1C1C1E")
        case .ink:
            return UIColor(hex: "#000000")
        }
    }

    var uiTextColor: UIColor {
        switch self {
        case .auto:
            return UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: "#EDEDED") : UIColor(hex: "#141414") }
        case .paper, .mist, .fog:
            return UIColor(hex: "#141414")
        case .slate, .ink:
            return UIColor(hex: "#EDEDED")
        }
    }
}
