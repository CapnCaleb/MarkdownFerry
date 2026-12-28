import SwiftUI
import FerryKit

/// The documents one Mac is vending, and the passcode prompt when it is not paired.
struct MacLibraryView: View {
    var model: MacLibraryModel
    var session: ViewerSession
    var opener: DocumentOpener

    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmingUnpair = false

    var body: some View {
        Group {
            switch model.phase {
            case .idle, .connecting:
                ProgressView("Connecting")
            case .needsPasscode:
                PasscodeEntryView(model: model) {
                    session.refreshPaired()
                }
            case .connected:
                documentList
            case .failed(let failure):
                if model.documents.isEmpty {
                    failureView(failure)
                } else {
                    documentList
                }
            }
        }
        .navigationTitle(model.macName)
        .toolbar {
            if model.hasStoredKey {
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
            Task { await model.refresh() }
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
                List(model.documents, id: \.id) { document in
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
                        VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
                            Text(document.displayName)
                                .foregroundStyle(.primary)
                            Text(document.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityHint(
                        supportsMultipleWindows ? "Opens in a new window" : "Opens this document"
                    )
                }
                .refreshable {
                    await model.refresh()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if case .failed = model.phase, !model.documents.isEmpty {
                Button("Try Again") {
                    Task { await model.retry() }
                }
                .buttonStyle(.bordered)
                .padding(.bottom, ViewerLayout.padding)
            }
        }
    }

    private func failureView(_ failure: FerryMacLink.Failure) -> some View {
        ContentUnavailableView {
            Label("Couldn't Connect", systemImage: "wifi.exclamationmark")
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
            "This Mac needs the code shown on its screen."
        case .unavailable:
            "Pairing is unavailable."
        case .disconnected:
            "The Mac did not answer."
        case .wrongMac:
            "That was a different Mac."
        case .version:
            "This Mac has a different version of MarkdownFerry. Update both apps."
        }
    }
}
