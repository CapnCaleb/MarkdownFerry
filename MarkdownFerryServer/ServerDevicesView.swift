import SwiftUI
import FerryKit

/// The current passcode, and each trusted device with an unpair control.
struct ServerDevicesView: View {
    var devices: ServerDevices

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
            Text("Pairing")
                .font(.headline)

            if let passcode = devices.passcode {
                Text("A new device uses this code")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(passcode.digits)
                    .font(.title.monospaced())
                    .textSelection(.enabled)
                    .accessibilityLabel("Pairing code \(passcode.digits)")
            } else {
                Text(devices.status ?? "Pairing is unavailable.")
                    .foregroundStyle(.secondary)
            }

            Text("Trusted devices")
                .font(.subheadline)
                .padding(.top, ServerLayout.captionSpacing)

            if devices.trusted.isEmpty {
                Text("No trusted devices yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(devices.trusted, id: \.self) { peer in
                    HStack(spacing: ServerLayout.rowSpacing) {
                        Text(peer.rawValue.uuidString)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: ServerLayout.rowSpacing)
                        Button("Unpair") {
                            devices.unpair(peer)
                        }
                    }
                }
            }

            if devices.passcode != nil, let status = devices.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(ServerLayout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    ServerDevicesView(devices: .unavailable())
        .frame(width: ServerLayout.width)
}
