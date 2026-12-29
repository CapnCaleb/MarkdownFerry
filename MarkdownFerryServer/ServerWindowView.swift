import SwiftUI

/// The server window. It lists vended files, watched folders, received reviews, and trusted devices. It does not render markdown.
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
