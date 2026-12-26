import SwiftUI

@main
struct PaperlessFinderApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Paperless Finder") {
            SettingsView().environmentObject(model).frame(minWidth: 480, minHeight: 460)
        }
        .windowResizability(.contentSize)
    }
}
