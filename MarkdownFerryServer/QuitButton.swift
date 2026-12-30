import AppKit
import SwiftUI

/// Quits the app. It is in the window, the menu bar panel, and the app menu, so Command-Q works in each.
struct QuitButton: View {
    var body: some View {
        Button("Quit MarkdownFerry") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
