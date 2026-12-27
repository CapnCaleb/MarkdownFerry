import SwiftUI

@main
struct MarkdownFerryApp: App {
    @State private var session = ViewerSession()

    var body: some Scene {
        WindowGroup {
            MacBrowserView(session: session)
        }

        WindowGroup(for: DocumentWindowID.self) { $windowID in
            DocumentWindowView(session: session, windowID: windowID)
        }
        .defaultSize(width: ViewerLayout.documentWidth, height: ViewerLayout.documentHeight)
    }
}
