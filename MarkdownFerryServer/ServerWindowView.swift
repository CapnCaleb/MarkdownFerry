import SwiftUI

/// The server window. It lists vended files, watched folders, received reviews, trusted devices, and Quit. It does not render markdown.
struct ServerWindowView: View {
    var session: ServerSession

    var body: some View {
        VStack(spacing: 0) {
            ServerDocumentsView(documents: session.documents)
                .frame(maxHeight: .infinity)
            Divider()
            ServerFoldersView(folders: session.folders)
            Divider()
            ServerReviewsView(reviews: session.reviews)
            Divider()
            ServerDevicesView(devices: session.devices)
            Divider()
            HStack {
                Spacer()
                QuitButton()
            }
            .padding(.horizontal, ServerLayout.padding)
            .padding(.vertical, ServerLayout.rowSpacing)
        }
        .frame(minWidth: ServerLayout.minimumWidth, minHeight: ServerLayout.minimumHeight)
        .onDrop(of: VendedFileRules.dropTypes, isTargeted: nil) { providers in
            session.receive(providers)
        }
    }
}

#Preview {
    ServerWindowView(session: .preview)
        .frame(width: ServerLayout.width, height: ServerLayout.height)
}
