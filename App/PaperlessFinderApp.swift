import SwiftUI
import Sparkle

@main
struct PaperlessFinderApp: App {
    @StateObject private var model = AppModel()
    // Checks the appcast in the background and installs signed updates (see SUFeedURL).
    private let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    var body: some Scene {
        WindowGroup("Paperless Finder") {
            SettingsView().environmentObject(model).frame(minWidth: 480, minHeight: 460)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) { CheckForUpdatesView(updater: updater.updater) }
        }
    }
}

/// "Check for Updates…" menu item, disabled while a check is already running.
private struct CheckForUpdatesView: View {
    let updater: SPUUpdater
    @State private var canCheck = false

    var body: some View {
        Button("Check for Updates…") { updater.checkForUpdates() }
            .disabled(!canCheck)
            .onReceive(updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
    }
}
