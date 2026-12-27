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
                ForEach(devices.trusted) { device in
                    HStack(spacing: ServerLayout.rowSpacing) {
                        Text(device.label)
                            .font(device.showsName ? .body : .caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(device.showsName ? .tail : .middle)
                        Spacer(minLength: ServerLayout.rowSpacing)
                        Button("Unpair") {
                            devices.unpair(device.id)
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
