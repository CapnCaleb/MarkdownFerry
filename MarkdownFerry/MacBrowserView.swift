import SwiftUI
import FerryKit

/// Macs found on the local network, and the documents of the one you select.
struct MacBrowserView: View {
    var session: ViewerSession
    var opener: DocumentOpener

    @State private var selection: FerryDeviceID?

    var body: some View {
        let macs = session.knownMacs
        NavigationSplitView {
            Group {
                if macs.isEmpty {
                    emptyMacs
                } else {
                    List(selection: $selection) {
                        ForEach(macs) { mac in
                            MacRow(mac: mac)
                                .tag(mac.id)
                        }
                    }
                }
            }
            .navigationTitle("Macs")
            .onAppear { session.refreshPaired() }
        } detail: {
            detail(macs)
        }
        // A Mac that was reset has a new id. Whoever was looking at it keeps looking at it.
        .onChange(of: macs) { _, macs in
            if let selection, let same = macs.first(where: { $0.replaces == selection }) {
                self.selection = same.id
            }
        }
    }

    @ViewBuilder
    private func detail(_ macs: [KnownMac]) -> some View {
        if let selection, let mac = macs.first(where: { $0.id == selection }) {
            MacLibraryLoader(mac: mac, session: session, opener: opener)
                .id(mac.id)
        } else if let selection, let model = session.existingLibrary(selection) {
            // Not paired and not on the network, so it has no row. It stays up until something else is chosen.
            MacLibraryView(model: model, session: session, opener: opener) {
                session.refreshPaired()
            }
        } else if !session.pairingAvailable {
            ContentUnavailableView(
                "Pairing Is Unavailable",
                systemImage: "key",
                description: Text("This iPhone could not open its pairing keys.")
            )
        } else {
            ContentUnavailableView(
                "Select a Mac",
                image: "FerryIcon",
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
                image: "FerryIcon",
                description: Text("Open MarkdownFerry on your Mac.")
            )
        case .idle:
            ProgressView("Looking for Macs")
        }
    }
}

private struct MacLibraryLoader: View {
    var mac: KnownMac
    var session: ViewerSession
    var opener: DocumentOpener
    @State private var model: MacLibraryModel?

    var body: some View {
        Group {
            if let model {
                MacLibraryView(model: model, session: session, opener: opener) {
                    session.finishedPairing(mac)
                }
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
    }
}

private struct MacRow: View {
    var mac: KnownMac

    var body: some View {
        HStack(spacing: ViewerLayout.rowSpacing) {
            Image(systemName: "desktopcomputer")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
                Text(mac.name)
                if mac.isPaired {
                    Text(mac.discovered == nil ? "Paired, not reachable" : "Paired")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

#Preview {
    MacBrowserView(
        session: ViewerSession(browsing: false, pairing: nil),
        opener: DocumentOpener()
    )
}
