import SwiftUI

/// Passcode the viewer types on its first connection.
struct ServerPasscodeView: View {
    let passcode: String?

    var body: some View {
        VStack {
            if let passcode {
                Text("Pairing code")
                    .font(.headline)
                Text(passcode)
                    .font(.title.monospaced())
                    .textSelection(.enabled)
            }
            ServerPlaceholderView()
        }
        .padding()
    }
}

#Preview {
    ServerPasscodeView(passcode: "042815")
}
