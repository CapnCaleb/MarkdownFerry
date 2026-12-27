import SwiftUI
import FerryKit

/// Macs found on the local network, and the documents of the one you select.
struct MacBrowserView: View {
    var session: ViewerSession
    var opener: DocumentOpener

    @State private var selection: FerryDeviceID?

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
            .onAppear { session.refreshPaired() }
        } detail: {
            detail
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let selection, let mac = session.browser.macs.first(where: { $0.id == selection }) {
            MacLibraryLoader(mac: mac, session: session, opener: opener)
        } else if let selection, let model = session.existingLibrary(selection) {
            MacLibraryView(model: model, session: session, opener: opener)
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
    var opener: DocumentOpener
    @State private var model: MacLibraryModel?

    var body: some View {
        Group {
            if let model {
                MacLibraryView(model: model, session: session, opener: opener)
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
    MacBrowserView(
        session: ViewerSession(browsing: false, pairing: nil),
        opener: DocumentOpener()
    )
}
