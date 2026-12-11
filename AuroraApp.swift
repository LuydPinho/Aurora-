import SwiftUI

@main
struct AuroraApp: App {
    @StateObject private var theme = ThemeStore()
    @StateObject private var player = PlayerManager()
    @StateObject private var library = Library()
    @StateObject private var store = Store.shared
    @StateObject private var toast = Toaster()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(theme)
                .environmentObject(player)
                .environmentObject(library)
                .environmentObject(store)
                .environmentObject(toast)
                .preferredColorScheme(theme.scheme)
                .tint(theme.accent)
        }
    }
}
