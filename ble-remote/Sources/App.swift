import SwiftUI
import UIKit

@main
struct BLECtrlApp: App {
    @StateObject private var updates = UpdateChecker(
        endpoint: URL(string: "https://ble.lingyan.cyou/version.json")!
    )
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .ignoresSafeArea()
                .preferredColorScheme(nil)
                .onAppear { updates.check() }
                .onChange(of: scenePhase) { phase in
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

/// 把 UIKit 的网页壳塞进 SwiftUI
struct RootView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ToyViewController {
        ToyViewController()
    }

    func updateUIViewController(_ uiViewController: ToyViewController, context: Context) {}
}
