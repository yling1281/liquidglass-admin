import SwiftUI

@main
struct PageReaderApp: App {
    @StateObject private var library = Library.shared
    @StateObject private var updates = UpdateChecker()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(library)
                .preferredColorScheme(library.settings.appearance.colorScheme)
                .onAppear {
                    library.load()
                    updates.check()
                }
                .onOpenURL { url in
                    library.importFiles([url])
                }
                .onChange(of: scenePhase) { phase in
                    // 回到前台再对一次：用户从浏览器装完回来能立刻放行
                    if phase == .active { updates.check() }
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
