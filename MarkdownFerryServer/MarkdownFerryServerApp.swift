import SwiftUI

/// Sizes for the server window. The menu bar panel and the normal window share them.
enum ServerLayout {
    static let minimumWidth: CGFloat = 320
    static let minimumHeight: CGFloat = 770
    static let width: CGFloat = 360
    static let height: CGFloat = 890
    /// Room for two watched folders. The rest scroll.
    static let foldersHeight: CGFloat = 120
    /// Room for three received reviews. The rest scroll.
    static let reviewsHeight: CGFloat = 170
    static let documentsPreviewHeight: CGFloat = 240
    static let padding: CGFloat = 16
    static let sectionSpacing: CGFloat = 12
    static let rowSpacing: CGFloat = 8
    static let captionSpacing: CGFloat = 2
    static let emptyIconSize: CGFloat = 48
    /// How strongly the reviews folder warning is colored behind its text.
    static let warningTint = 0.12
}

enum ServerWindow {
    static let id = "server"

    /// Puts the open window above other apps' windows without taking the keyboard from them.
    @MainActor
    static func showWithoutActivating() {
        NSApp.windows.first { $0.identifier?.rawValue == id }?.orderFrontRegardless()
    }
}

@main
struct MarkdownFerryServerApp: App {
    #if DEBUG
    @State private var session = DebugServerFixture.makeSession()
    #else
    @State private var session = ServerSession()
    #endif

    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("MarkdownFerry", id: ServerWindow.id) {
            ServerWindowView(session: session)
                #if DEBUG
                .onAppear { DebugServerFixture.start(session) }
                .redacted(reason: DebugServerFixture.hidesPasscode ? .privacy : [])
                #endif
        }
        .defaultLaunchBehavior(.presented)
        .defaultSize(width: ServerLayout.width, height: ServerLayout.height)
        .restorationBehavior(.disabled)
        .commands {
            // The menu bar is hidden, but its shortcuts work whenever this app is active.
            CommandGroup(replacing: .appTermination) {
                QuitButton()
            }
        }
        // A review was turned away. The warning comes into view, and the panel waits for a click.
        .onChange(of: session.reviews.refusalCount) {
            openWindow(id: ServerWindow.id)
            ServerWindow.showWithoutActivating()
        }

        // One click opens this panel. The panel is the drop target. See docs/decisions/0004.
        MenuBarExtra("MarkdownFerry", image: "MenuBarFerry") {
            ServerWindowView(session: session)
        }
        .menuBarExtraStyle(.window)
    }
}
