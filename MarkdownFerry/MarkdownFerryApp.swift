import Foundation
import SwiftUI

@main
struct MarkdownFerryApp: App {
    @State private var session = ViewerSession()
    @State private var opener = DocumentOpener()

    init() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            ViewerRootView(session: session, opener: opener)
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }

        WindowGroup(for: DocumentWindowID.self) { $windowID in
            DocumentWindowView(session: session, windowID: windowID)
                .handlesExternalEvents(preferring: [], allowing: [])
        }
        .defaultSize(width: ViewerLayout.documentWidth, height: ViewerLayout.documentHeight)
        .handlesExternalEvents(matching: [])
    }
}
