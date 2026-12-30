import AppKit

/// The open panel for the reviews folder. SwiftUI's file importer has no New Folder button.
///
/// It opens only from a button someone clicked, and it is not modal.
@MainActor
enum ReviewsFolderPanel {
    private static weak var open: NSOpenPanel?

    /// Nil when it was cancelled, or is already on screen.
    static func choose(startingAt directory: URL) async -> URL? {
        // A menu bar app is not the active app, so the panel would open behind other windows.
        NSApp.activate()
        if let open {
            open.makeKeyAndOrderFront(nil)
            return nil
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = directory
        panel.message = "Choose where to save the reviews sent from your iPhone or iPad."
        panel.prompt = "Choose"
        open = panel
        defer { open = nil }
        return await panel.begin() == .OK ? panel.url : nil
    }
}
