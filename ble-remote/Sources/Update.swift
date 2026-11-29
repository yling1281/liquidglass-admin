import SwiftUI
import UIKit

/// 服务器上 `version.json` 的结构，两个 App 用的是同一套字段。
struct UpdateInfo: Decodable, Identifiable {
    let version: String
    let build: Int
    let url: String
    let notes: [String]?
    let force: Bool?

    var id: Int { build }
    var link: URL? { URL(string: url) }
    var isForce: Bool { force ?? true }
    var noteList: [String] { notes ?? [] }
}

/// 启动时对一次版本。只有服务器上的包确实比本机新才拦。
final class UpdateChecker: ObservableObject {
    @Published var pending: UpdateInfo?

    private let endpoint: URL

    init(endpoint: URL) {
        self.endpoint = endpoint
    }

    var currentBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    func check() {
        var req = URLRequest(url: endpoint)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self, let data,
                  let info = try? JSONDecoder().decode(UpdateInfo.self, from: data)
            else { return }

            DispatchQueue.main.async {
                if info.build > self.currentBuild, info.isForce {
                    self.pending = info
                } else {
                    self.pending = nil
                }
            }
        }.resume()
    }
}

private enum Tone {
    static let ink = Color(UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(white: 0.94, alpha: 1) : UIColor(white: 0.04, alpha: 1)
    })
    static let paper = Color(UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(white: 0.04, alpha: 1) : UIColor.white
    })
    static let dim = Color(UIColor(white: 0.54, alpha: 1))
    static let faint = Color(UIColor(white: 0.66, alpha: 1))
    static let line = Color(UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(white: 0.2, alpha: 1) : UIColor(white: 0.88, alpha: 1)
    })
}

/// 挡住整个界面的更新页：没有关闭按钮。
struct UpdateGate: View {
    let info: UpdateInfo
    let currentVersion: String
    let currentBuild: Int
    var onRetry: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Tone.paper.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Text("UPDATE REQUIRED")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1.8)
                    .foregroundColor(Tone.dim)

                Text("要更新一下才能用")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(Tone.ink)
                    .padding(.top, 14)

                Text("这个版本已经停止维护，装好新版再打开即可。")
                    .font(.system(size: 13))
                    .foregroundColor(Tone.dim)
                    .lineSpacing(6)
                    .padding(.top, 10)

                HStack(spacing: 0) {
                    cell("当前", currentVersion, currentBuild)
                    Rectangle().fill(Tone.line).frame(width: 0.5, height: 32)
                    cell("最新", info.version, info.build)
                }
                .padding(.vertical, 20)

                Rectangle().fill(Tone.line).frame(height: 0.5)

                if !info.noteList.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(info.noteList, id: \.self) { note in
                            HStack(alignment: .top, spacing: 9) {
                                Rectangle()
                                    .fill(Tone.line)
                                    .frame(width: 10, height: 0.5)
                                    .padding(.top, 8)
                                Text(note)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(Tone.ink)
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 18)
                }

                Spacer(minLength: 24)

                Button {
                    if let u = info.link { openURL(u) }
                } label: {
                    HStack {
                        Text("下载新版本")
                            .font(.system(size: 15, weight: .medium))
                        Spacer()
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Tone.paper)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tone.ink)
                    )
                }
                .buttonStyle(.plain)

                Button(action: onRetry) {
                    Text("已经装好了，重新检查")
                        .font(.system(size: 12))
                        .foregroundColor(Tone.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(.horizontal, 26)
            .padding(.top, 34)
            .padding(.bottom, 30)
        }
    }

    private func cell(_ label: String, _ version: String, _ build: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Tone.dim)
            Text(version)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundColor(Tone.ink)
            Text("build \(build)")
                .font(.system(size: 10))
                .foregroundColor(Tone.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
    }
}
