import SwiftUI
import FerryKit

@main
struct MarkdownFerryApp: App {
    @State private var session = ViewerSession()

    init() {
        _ = FerryKit.moduleName
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(session)
        }
    }
}
