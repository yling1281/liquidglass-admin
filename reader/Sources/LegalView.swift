import SwiftUI

/// 条款正文来源：云端 → 本机缓存 → 内置随包文本。
/// App 内直接读，不走浏览器。
final class LegalStore: ObservableObject {
    enum Source {
        case remote, cache, bundled

        var label: String {
            switch self {
            case .remote: return "已取到云端最新文本"
            case .cache: return "离线 · 读取上次缓存"
            case .bundled: return "离线 · 读取内置文本"
            }
        }
    }

    @Published private(set) var text = ""
    @Published private(set) var source: Source = .bundled
    @Published private(set) var loading = false
    @Published private(set) var failed = false

    private static let remote = URL(string: "https://reader.lingyan.cyou/legal.txt")!

    static var cacheURL: URL {
        Library.docs.appendingPathComponent("legal-cache.txt")
    }

    private static var bundledText: String? {
        guard let url = Bundle.main.url(forResource: "legal", withExtension: "txt") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// 先垫上本机已有的内容，再静默去云端要一份新的。
    func load() {
        if let cached = try? String(contentsOf: LegalStore.cacheURL, encoding: .utf8),
           !cached.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = cached
            source = .cache
        } else if let bundled = LegalStore.bundledText {
            text = bundled
            source = .bundled
        }
        refresh()
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        failed = false

        var req = URLRequest(url: LegalStore.remote)
        req.timeoutInterval = 10
        req.cachePolicy = .reloadRevalidatingCacheData

        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self else { return }
            var fresh: String?
            if let data, let s = String(data: data, encoding: .utf8),
               s.trimmingCharacters(in: .whitespacesAndNewlines).count > 200 {
                fresh = s
                try? s.write(to: LegalStore.cacheURL, atomically: true, encoding: .utf8)
            }
            DispatchQueue.main.async {
                self.loading = false
                if let fresh = fresh {
                    self.text = fresh
                    self.source = .remote
                } else {
                    self.failed = true
                }
            }
        }.resume()
    }
}

struct LegalView: View {
    @StateObject private var store = LegalStore()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                ScrollView {
                    Text(store.text.isEmpty ? "正在读取…" : store.text)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(Ink.black)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 18)
                        .padding(.bottom, 50)
                }

                footer
            }
        }
        .onAppear { store.load() }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("条款与政策")
                        .font(.system(size: 17, weight: .semibold, design: .serif))
                        .foregroundColor(Ink.black)
                    Text(store.loading ? "正在取云端最新文本…" : store.source.label)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Ink.faint)
                }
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
            .padding(.bottom, 12)

            Hairline()
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 10) {
                Text("内容随云端更新，打开即取最新；无网络时读本机文本。")
                    .font(.system(size: 10))
                    .foregroundColor(Ink.faint)
                    .lineLimit(2)
                Spacer(minLength: 6)
                Button {
                    store.refresh()
                } label: {
                    Text(store.loading ? "获取中" : (store.failed ? "重试" : "刷新"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(store.loading ? Ink.faint : Ink.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Ink.line, lineWidth: 1)
                        )
                }
                .buttonStyle(PressableStyle())
                .disabled(store.loading)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
    }
}
