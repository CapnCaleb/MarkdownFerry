import SwiftUI
import FerryKit

@main
struct MarkdownFerryServerApp: App {
    init() {
        _ = FerryKit.moduleName
    }

    var body: some Scene {
        Window("MarkdownFerry", id: ServerWindow.id) {
            ServerPlaceholderView()
        }
        .defaultLaunchBehavior(.presented)

        MenuBarExtra("MarkdownFerry", systemImage: "doc.text") {
            WindowVisibilityToggle(windowID: ServerWindow.id)
        }
        .menuBarExtraStyle(.menu)
    }
}

enum ServerWindow {
    static let id = "server"
}
