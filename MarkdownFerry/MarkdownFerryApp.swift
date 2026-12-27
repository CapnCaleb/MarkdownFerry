import Foundation
import SwiftUI

@main
struct MarkdownFerryApp: App {
    @State private var session = ViewerSession()

    init() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            ViewerRootView(session: session)
        }

        WindowGroup(for: DocumentWindowID.self) { $windowID in
            DocumentWindowView(session: session, windowID: windowID)
        }
        .defaultSize(width: ViewerLayout.documentWidth, height: ViewerLayout.documentHeight)
        .handlesExternalEvents(matching: [])
    }
}
