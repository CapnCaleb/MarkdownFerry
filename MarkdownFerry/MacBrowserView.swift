import SwiftUI
import FerryKit

/// Macs found on the local network, and the documents of the one you select.
struct MacBrowserView: View {
    var session: ViewerSession

    @Environment(\.openWindow) private var openWindow
    @State private var selection: FerryDeviceID?
    @State private var importing = false
    @State private var importError: LocalMarkdownError?

    var body: some View {
        NavigationSplitView {
            Group {
                if session.browser.macs.isEmpty {
                    emptyMacs
                } else {
                    List(selection: $selection) {
                        ForEach(session.browser.macs) { mac in
                            MacRow(mac: mac, paired: session.isPaired(mac.id))
                                .tag(mac.id)
                        }
                    }
                }
            }
            .navigationTitle("Macs")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        importing = true
                    } label: {
                        Image(systemName: "folder")
                    }
                    .accessibilityLabel("Open File")
                }
            }
            .onAppear { session.refreshPaired() }
        } detail: {
            detail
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

    @ViewBuilder
    private var detail: some View {
        if let selection, let mac = session.browser.macs.first(where: { $0.id == selection }) {
            MacLibraryLoader(mac: mac, session: session)
        } else if let selection, let model = session.existingLibrary(selection) {
            MacLibraryView(model: model, session: session)
        } else if !session.pairingAvailable {
            ContentUnavailableView(
                "Pairing Is Unavailable",
                systemImage: "key",
                description: Text("This iPhone could not open its pairing keys.")
            )
        } else {
            ContentUnavailableView(
                "Select a Mac",
                systemImage: "desktopcomputer",
                description: Text("Macs on your network are listed here.")
            )
        }
    }

    @ViewBuilder
    private var emptyMacs: some View {
        switch session.browser.state {
        case .failed:
            ContentUnavailableView(
                "Local Network",
                systemImage: "wifi.exclamationmark",
                description: Text("MarkdownFerry could not look for Macs.")
            )
        case .ready:
            ContentUnavailableView(
                "No Macs",
                systemImage: "desktopcomputer",
                description: Text("Open MarkdownFerry on your Mac.")
            )
        case .idle:
            ProgressView("Looking for Macs")
        }
    }
}

private struct MacLibraryLoader: View {
    var mac: DiscoveredMac
    var session: ViewerSession
    @State private var model: MacLibraryModel?

    var body: some View {
        Group {
            if let model {
                MacLibraryView(model: model, session: session)
            } else if session.pairingAvailable {
                ProgressView("Connecting")
            } else {
                ContentUnavailableView(
                    "Pairing Is Unavailable",
                    systemImage: "key",
                    description: Text("This iPhone could not open its pairing keys.")
                )
            }
        }
        .task(id: mac.id) {
            model = session.library(for: mac)
        }
        .onChange(of: mac.endpoint) { _, endpoint in
            model?.use(endpoint: endpoint)
        }
    }
}

private struct MacRow: View {
    var mac: DiscoveredMac
    var paired: Bool

    var body: some View {
        HStack(spacing: ViewerLayout.rowSpacing) {
            Image(systemName: "desktopcomputer")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
                Text(mac.name)
                if paired {
                    Text("Paired")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

#Preview {
    MacBrowserView(session: ViewerSession(browsing: false, pairing: nil))
}
