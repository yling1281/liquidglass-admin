import SwiftUI
import UIKit

@main
struct BLECtrlApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .ignoresSafeArea()
                .preferredColorScheme(nil)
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
