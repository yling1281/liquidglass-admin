import SwiftUI

@main
struct PageReaderApp: App {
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
                    library.importFiles([url])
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
