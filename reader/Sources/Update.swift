import SwiftUI
import UIKit

/// 服务器上 `version.json` 的结构。
/// 放在官网根目录，改一行就能推更新，不用重新发版。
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

/// 启动时对一次版本。只有服务器上的包**确实比本机新**才拦，
/// 否则装上最新版的人会被自己的清单反复弹。
final class UpdateChecker: ObservableObject {
    @Published var pending: UpdateInfo?

    private let endpoint = URL(string: "https://reader.lingyan.cyou/version.json")!

    var currentBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    func check() {
        var req = URLRequest(url: endpoint)
        req.timeoutInterval = 8
        // 强制更新最怕读到缓存里的旧清单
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

/// 挡住整个界面的更新页：没有关闭按钮，也没法下滑关掉。
struct UpdateGate: View {
    let info: UpdateInfo
    let currentVersion: String
    let currentBuild: Int
    var onRetry: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "UPDATE REQUIRED")

                Text("要更新一下才能用")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundColor(Ink.black)
                    .padding(.top, 14)

                Text("这个版本已经停止维护。装好新版再打开，书架和阅读进度都存在本机，不会丢。")
                    .font(.system(size: 13))
                    .foregroundColor(Ink.dim)
                    .lineSpacing(6)
                    .padding(.top, 10)

                HStack(spacing: 0) {
                    versionCell("当前", currentVersion, "\(currentBuild)")
                    VHairline().frame(height: 32)
                    versionCell("最新", info.version, "\(info.build)")
                }
                .padding(.vertical, 20)

                Hairline()

                if !info.noteList.isEmpty {
                    VStack(alignment: .leading, spacing: 11) {
                        Eyebrow(text: "WHAT'S NEW")
                            .padding(.bottom, 2)
                        ForEach(info.noteList, id: \.self) { note in
                            HStack(alignment: .top, spacing: 9) {
                                Rectangle()
                                    .fill(Ink.lineStrong)
                                    .frame(width: 10, height: 0.5)
                                    .padding(.top, 8)
                                Text(note)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(Ink.black)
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
                    .foregroundColor(Ink.paper)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ink.black)
                    )
                }
                .buttonStyle(PressableStyle())

                Button(action: onRetry) {
                    Text("已经装好了，重新检查")
                        .font(.system(size: 12))
                        .foregroundColor(Ink.dim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 6)
            }
            .padding(.horizontal, 26)
            .padding(.top, 34)
            .padding(.bottom, 30)
        }
    }

    private func versionCell(_ label: String, _ version: String, _ build: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: label)
            Text(version)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundColor(Ink.black)
            Text("build \(build)")
                .font(.system(size: 10))
                .foregroundColor(Ink.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
    }
}
