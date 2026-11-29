import UIKit
import CoreText

/// 字体：系统 / 衬线（New York）两种内置，外加用户导入的字体文件。
/// 导入的字体拷进 Documents/Fonts，每次启动用 CoreText 注册进当前进程。
enum FontLibrary {

    static let fontExtensions: Set<String> = ["ttf", "otf", "ttc", "otc"]

    static var dir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Fonts", isDirectory: true)
    }

    static func registerAll() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for f in files where fontExtensions.contains(f.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(f as CFURL, .process, nil)
        }
    }

    /// 导入一个字体文件，返回它所属的字体家族名
    @discardableResult
    static func importFont(from url: URL) throws -> String {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let before = Set(UIFont.familyNames)

        let dest = dir.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: url, to: dest)

        CTFontManagerRegisterFontsForURL(dest as CFURL, .process, nil)

        let after = Set(UIFont.familyNames)
        if let added = after.subtracting(before).first { return added }

        // 家族列表没变化时，直接问这个文件
        if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(dest as CFURL) as? [CTFontDescriptor],
           let d = descriptors.first,
           let fam = CTFontDescriptorCopyAttribute(d, kCTFontFamilyNameAttribute) as? String {
            return fam
        }
        throw ZipFailure.badArchive
    }

    static func uiFont(key: String, size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: size)
        if key == "system" { return base }
        if key == "serif" {
            if let d = base.fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: d, size: size)
            }
            return base
        }
        if key.hasPrefix("family:") {
            let family = String(key.dropFirst("family:".count))
            if let name = UIFont.fontNames(forFamilyName: family).first,
               let f = UIFont(name: name, size: size) {
                return f
            }
        }
        return base
    }

    static func displayName(for key: String) -> String {
        if key == "system" { return "系统" }
        if key == "serif" { return "衬线" }
        if key.hasPrefix("family:") { return String(key.dropFirst("family:".count)) }
        return key
    }
}
