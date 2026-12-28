import SwiftUI
import FerryKit

/// History and the Mac list. Opening a file, from the plus button or from Open In, lands here.
struct ViewerRootView: View {
    var session: ViewerSession
    var opener: DocumentOpener

    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @State private var section = ViewerSection.history
    @State private var importing = false
    @State private var importError: LocalMarkdownError?

    var body: some View {
        let pendingFileURL = opener.pendingFileURL
        TabView(selection: $section) {
            Tab("History", systemImage: "clock", value: ViewerSection.history) {
                HistoryView(model: session.history) {
                    importing = true
                }
            }
            Tab("Macs", systemImage: "desktopcomputer", value: ViewerSection.macs) {
                MacBrowserView(session: session, opener: opener)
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
            opener.receive(fileURL: url)
        }
        .onChange(of: pendingFileURL, initial: true) { _, url in
            guard url != nil else { return }
            for fileURL in opener.takePendingFileURLs() {
                openImported(fileURL)
                opener.finishedOpening(fileURL)
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { opener.presented != nil },
                set: { isPresented in
                    if !isPresented {
                        opener.dismiss(in: session)
                    }
                }
            )
        ) {
            InAppDocumentCover(session: session, opener: opener)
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
        #if DEBUG
        .task {
            guard opener.presented == nil, let windowID = DebugLaunchFixture.open(in: session) else { return }
            open(windowID)
        }
        #endif
    }

    private func openImported(_ url: URL) {
        do {
            let windowID = try session.openFile(at: url)
            open(windowID)
        } catch {
            importError = error
        }
    }

    private func open(_ windowID: DocumentWindowID) {
        opener.openDocument(
            windowID,
            in: session,
            supportsMultipleWindows: supportsMultipleWindows
        ) { id in
            openWindow(value: id)
        }
    }
}

/// The document covering this scene. Closing it drops that document's text.
///
/// The id is kept while the cover dismisses, so the page stays up through the animation.
private struct InAppDocumentCover: View {
    var session: ViewerSession
    var opener: DocumentOpener

    @State private var windowID: DocumentWindowID?

    init(session: ViewerSession, opener: DocumentOpener) {
        self.session = session
        self.opener = opener
        _windowID = State(initialValue: opener.presented)
    }

    var body: some View {
        Group {
            if let windowID {
                DocumentWindowView(
                    session: session,
                    windowID: windowID,
                    onDismiss: { opener.dismiss(in: session) }
                )
                .id(windowID)
            } else {
                ProgressView("Opening")
            }
        }
        .onChange(of: opener.presented) { _, presented in
            if let presented {
                windowID = presented
            }
        }
    }
}

private enum ViewerSection: Hashable {
    case history
    case macs
}
