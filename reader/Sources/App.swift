import SwiftUI
import UIKit

@main
struct PageReaderApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var library = Library.shared
    @StateObject private var updates = UpdateChecker()
    @StateObject private var consent = ConsentStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(library)
                .preferredColorScheme(library.settings.appearance.colorScheme)
                .onAppear {
                    library.load()
                    // 没同意条款之前不检查更新，否则更新页会盖在同意页上面
                    if consent.accepted { updates.check() }
                }
                .onOpenURL { url in
                    // 只接文件；pagereader:// 那条深链由书库自己处理
                    if url.isFileURL { library.enqueueFiles([url]) }
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active, consent.accepted { updates.check() }
                }
                .overlay {
                    if !consent.accepted {
                        ConsentGate(
                            onAccept: { consent.accept() },
                            onDecline: { quitAfterDecline() }
                        )
                        .transition(.opacity)
                    }
                }
                .fullScreenCover(item: $updates.pending) { info in
                    UpdateGate(
                        info: info,
                        currentVersion: updates.currentVersion,
                        currentBuild: updates.currentBuild,
                        onRetry: { updates.check() }
                    )
                    .interactiveDismissDisabled(true)
                }
        }
    }
}

/// 「文件」里长按 TXT → 共享 →「页」，或者点「用其他应用打开」选「页」，
/// 走的是 document open 这条老回调，SwiftUI 的 onOpenURL 不一定会响，所以两者都接。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.isFileURL else { return false }
        Library.shared.enqueueFiles([url])
        return true
    }
}
