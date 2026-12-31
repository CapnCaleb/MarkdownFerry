import SwiftUI
import FerryKit

/// The documents one Mac is vending, and the passcode prompt when it is not paired.
struct MacLibraryView: View {
    var model: MacLibraryModel
    var session: ViewerSession
    var opener: DocumentOpener
    var onPaired: () -> Void

    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmingUnpair = false

    var body: some View {
        Group {
            switch model.phase {
            case .idle, .connecting:
                // Coming back from the background reconnects. The rows stay up for the moment that takes.
                if model.documents.isEmpty {
                    ProgressView("Connecting")
                } else {
                    documentList
                }
            case .needsPasscode:
                PasscodeEntryView(model: model, onPaired: onPaired)
            case .connected:
                documentList
            case .failed(let failure):
                failureView(failure)
            }
        }
        .navigationTitle(model.macName)
        .toolbar {
            // Pair is the only trailing button while a code is typed.
            if model.phase != .needsPasscode, model.hasStoredKey {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        confirmingUnpair = true
                    } label: {
                        Image(systemName: "person.badge.minus")
                    }
                    .accessibilityLabel("Unpair")
                }
            }
        }
        .confirmationDialog(
            "Unpair \(model.macName)?",
            isPresented: $confirmingUnpair,
            titleVisibility: .visible
        ) {
            Button("Unpair", role: .destructive) {
                model.unpair()
                session.refreshPaired()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This Mac will need a new code.")
        }
        .task {
            await model.connect()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await model.resume() }
        }
    }

    private var documentList: some View {
        Group {
            if model.documents.isEmpty {
                ContentUnavailableView(
                    "No Documents",
                    systemImage: "doc.text",
                    description: Text("Drag a file onto MarkdownFerry on your Mac.")
                )
            } else {
                let sections = model.sections
                List(sections) { section in
                    Section(section.title) {
                        ForEach(section.documents, id: \.id) { document in
                            row(document)
                        }
                    }
                }
                .animation(.default, value: sections)
                .refreshable {
                    await model.refresh()
                }
            }
        }
    }

    private func row(_ document: DocumentListing) -> some View {
        Button {
            let windowID = session.open(
                macID: model.macID,
                documentID: document.id,
                fileName: document.displayName,
                computerName: model.macName
            )
            opener.openDocument(
                windowID,
                in: session,
                supportsMultipleWindows: supportsMultipleWindows
            ) { id in
                openWindow(value: id)
            }
        } label: {
            DocumentRowLabel(document: document)
        }
        .accessibilityHint(
            supportsMultipleWindows ? "Opens in a new window" : "Opens this document"
        )
    }

    private func failureView(_ failure: FerryMacLink.Failure) -> some View {
        ContentUnavailableView {
            Label(
                failure == .unreachable ? "MarkdownFerry Server Isn't Reachable" : "Couldn't Connect",
                systemImage: "wifi.exclamationmark"
            )
        } description: {
            Text(description(for: failure))
        } actions: {
            Button("Try Again") {
                Task { await model.retry() }
            }
        }
    }

    private func description(for failure: FerryMacLink.Failure) -> String {
        switch failure {
        case .handshake:
            "The Mac did not finish pairing."
        case .unavailable:
            "Pairing is unavailable."
        case .unreachable:
            "Start it on \(model.macName), and make sure both devices are on the same network."
        case .wrongMac:
            "That was a different Mac."
        case .version:
            "This Mac has a different version of MarkdownFerry. Update both apps."
        }
    }
}
