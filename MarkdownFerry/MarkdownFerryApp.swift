import SwiftUI
import FerryKit

@main
struct MarkdownFerryApp: App {
    init() {
        _ = FerryKit.moduleName
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
