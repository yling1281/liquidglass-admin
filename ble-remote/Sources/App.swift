import SwiftUI
import UIKit

@main
struct BLECtrlApp: App {
    @StateObject private var updates = UpdateChecker(
        endpoint: URL(string: "https://ble.lingyan.cyou/version.json")!
    )
    @StateObject private var consent = ConsentStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .ignoresSafeArea()

                // 用 ZStack 而不是 overlay：网页壳铺满整屏，
                // 但同意页要老老实实待在安全区内，不然字会钻到刘海底下
                if !consent.accepted {
                    ConsentGate(
                        onAccept: { consent.accept() },
                        onDecline: { quitAfterDecline() }
                    )
                }
            }
            .preferredColorScheme(nil)
            .onAppear {
                // 同意条款之前不查更新，避免更新页盖在同意页上
                if consent.accepted { updates.check() }
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active, consent.accepted { updates.check() }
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
