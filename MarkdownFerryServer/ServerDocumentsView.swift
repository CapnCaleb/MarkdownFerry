import AppKit
import SwiftUI
import FerryKit

/// The files currently being vended, each with a remove control, plus an import button.
struct ServerDocumentsView: View {
    var documents: ServerDocuments
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.sectionSpacing) {
            HStack {
                Text("Documents")
                    .font(.headline)
                Spacer()
                Button("Add…") {
                    // A menu bar app is not the active app, so the panel would open behind other windows.
                    NSApp.activate()
                    importing = true
                }
            }

            if documents.documents.isEmpty {
                VStack(spacing: ServerLayout.rowSpacing) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: ServerLayout.emptyIconSize, height: ServerLayout.emptyIconSize)
                        .accessibilityHidden(true)
                    Text("No documents")
                        .font(.headline)
                    Text("Drop markdown or plain text here, or click Add.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(documents.documents) { document in
                    HStack(alignment: .center, spacing: ServerLayout.rowSpacing) {
                        VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                            Text(document.displayName)
                                .lineLimit(1)
                            Text(document.locationHint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: ServerLayout.rowSpacing)
                        Button {
                            documents.remove(document.id)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(document.displayName)")
                        .help("Stop vending this file")
                    }
                }
                .listStyle(.inset)
            }

            if let status = documents.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(ServerLayout.padding)
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: VendedFileRules.importTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                documents.add(urls)
            case .failure:
                documents.importerFailed()
            }
        }
    }
}

#Preview {
    ServerDocumentsView(documents: ServerDocuments(registry: VendedDocumentRegistry()))
        .frame(width: ServerLayout.width, height: ServerLayout.documentsPreviewHeight)
}
