import SwiftUI

@main
struct PageReaderApp: App {
    @StateObject private var library = Library.shared

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(library)
                .preferredColorScheme(library.settings.appearance.colorScheme)
                .onAppear { library.load() }
                .onOpenURL { url in
                    library.importFiles([url])
                }
        }
    }
}
