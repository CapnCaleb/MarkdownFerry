import SwiftUI
import FerryKit

/// History and the Mac list. Opening a file, from the plus button or from Open In, lands here.
struct ViewerRootView: View {
    var session: ViewerSession

    @Environment(\.openWindow) private var openWindow
    @State private var section = ViewerSection.history
    @State private var importing = false
    @State private var importError: LocalMarkdownError?

    var body: some View {
        TabView(selection: $section) {
            Tab("History", systemImage: "clock", value: ViewerSection.history) {
                HistoryView(model: session.history) {
                    importing = true
                }
            }
            Tab("Macs", systemImage: "desktopcomputer", value: ViewerSection.macs) {
                MacBrowserView(session: session)
            }
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: LocalMarkdownFile.readableTypes,
            allowsMultipleSelection: false,
            onCompletion: { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                openImported(url)
            },
            onCancellation: {}
        )
        .onOpenURL { url in
            guard url.isFileURL else { return }
            openImported(url)
        }
        .alert(
            "Couldn't Open",
            isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError?.description ?? "")
        }
    }

    private func openImported(_ url: URL) {
        do {
            let windowID = try session.openFile(at: url)
            openWindow(value: windowID)
        } catch {
            importError = error
        }
    }
}

private enum ViewerSection: Hashable {
    case history
    case macs
}
