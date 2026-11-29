import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 原生文档选择器。
///
/// 没有用 SwiftUI 的 `.fileImporter`，因为它「点了没反应」有三个来源，全都踩上了：
/// 1. `allowsMultipleSelection: true` 时，「文件」要求先勾选条目「打开」才可用，
///    只点一下文件再点打开，什么都不会发生；
/// 2. 默认按 in-place 返回外部 URL，iCloud 里没下载完的书读出来直接抛错；
/// 3. 挂在 sheet 里（字体导入）时，present 会被正在呈现的 sheet 挡掉。
///
/// 这里换 UIKit + `asCopy: true`：系统先把文件拷进我们自己的沙盒临时目录，
/// 拿到的一定是可读的本地副本；单选模式点一下文件就返回，没有「打开」这一步。
struct DocPicker: UIViewControllerRepresentable {
    let types: [UTType]
    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        vc.allowsMultipleSelection = false
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {
        context.coordinator.onPick = onPick
    }

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onPick([])
        }
    }
}

/// 把选择器包成 sheet。选完先导入、再关页面，
/// 这样结果提示不会被「sheet 正在退出」的动画吞掉。
struct ImportSheet: View {
    let types: [UTType]
    var onFinish: ([URL]) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DocPicker(types: types) { urls in
            if !urls.isEmpty { onFinish(urls) }
            dismiss()
        }
        .ignoresSafeArea()
    }
}

/// 两类导入的允许类型。
/// 一律「标识符优先、扩展名兜底」：某些字体类型在系统里不一定有声明，
/// 猜不出来也不能让选择器把我需要的文件灰掉。
enum ImportKind {
    case book
    case font

    var types: [UTType] {
        switch self {
        case .book:
            return Self.resolve(
                ids: ["public.plain-text",
                      "public.text",
                      "net.daringfireball.markdown",
                      "org.idpf.epub-container"],
                exts: ["txt", "text", "md", "markdown", "epub"],
                fallback: [UTType.plainText]
            )
        case .font:
            return Self.resolve(
                ids: ["public.truetype-font",
                      "public.opentype-font",
                      "com.apple.truetype-fonts-collection"],
                exts: ["ttf", "otf", "ttc", "otc"],
                fallback: [UTType.data]
            )
        }
    }

    private static func resolve(ids: [String], exts: [String], fallback: [UTType]) -> [UTType] {
        var out: [UTType] = []
        var seen = Set<String>()
        for id in ids {
            if let t = UTType(id), seen.insert(t.identifier).inserted { out.append(t) }
        }
        for e in exts {
            if let t = UTType(filenameExtension: e), seen.insert(t.identifier).inserted {
                out.append(t)
            }
        }
        return out.isEmpty ? fallback : out
    }
}
