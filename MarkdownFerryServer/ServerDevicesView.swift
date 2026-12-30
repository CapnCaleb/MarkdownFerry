import SwiftUI
import FerryKit

/// The current passcode, and each trusted device with an unpair control. Says so when the keys cannot be read.
struct ServerDevicesView: View {
    var devices: ServerDevices
    @State private var confirmingReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
            Text("Pairing")
                .font(.headline)

            switch devices.access {
            case .opening:
                Text("Reading the pairing keys. If macOS asks to use the Keychain, choose Always Allow.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .denied:
                failure(
                    "Keychain Access Was Denied",
                    detail: "This Mac couldn't read its pairing keys because the Keychain request was denied or cancelled. "
                        + "Devices can't connect without them. Try again, and choose Always Allow each time macOS asks."
                )
            case .unreadable:
                failure(
                    "Can't Read the Pairing Keys",
                    detail: "This Mac couldn't read its pairing keys from the Keychain. Devices can't connect without them. "
                        + "If trying again doesn't help, reset pairing."
                )
            case .open:
                passcode
                trusted
            }
        }
        .padding(ServerLayout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog("Reset pairing on this Mac?", isPresented: $confirmingReset) {
            Button("Reset Pairing", role: .destructive) {
                Task { await devices.reset() }
            }
        } message: {
            Text("This deletes MarkdownFerry's pairing keys and makes new ones. Every iPhone and iPad has to pair again with a new code.")
        }
    }

    @ViewBuilder
    private var passcode: some View {
        if let passcode = devices.passcode {
            Text("A new device uses this code")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(passcode.digits)
                .font(.title.monospaced())
                .textSelection(.enabled)
                .accessibilityLabel("Pairing code \(passcode.digits)")
                .privacySensitive()
        }
    }

    @ViewBuilder
    private var trusted: some View {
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

        if let status = devices.status {
            Text(status)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func failure(_ title: String, detail: String) -> some View {
        ServerWarning(title, detail: detail) {
            Button("Try Again") {
                Task { await devices.open() }
            }
            .buttonStyle(.borderedProminent)
            Button("Reset Pairing…") {
                confirmingReset = true
            }
        }
    }
}

#Preview {
    ServerDevicesView(devices: ServerDevices(keys: KeychainPairingKeyStore()))
        .frame(width: ServerLayout.width)
}
