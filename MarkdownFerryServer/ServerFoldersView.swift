import AppKit
import SwiftUI
import FerryKit
import UniformTypeIdentifiers

/// The watched folders, each with Reveal in Finder and Stop Watching, plus the button that adds one.
struct ServerFoldersView: View {
    var folders: ServerFolders
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
            HStack {
                Text("Watched Folders")
                    .font(.headline)
                Spacer()
                Button("Watch Folder…") {
                    // A menu bar app is not the active app, so the panel would open behind other windows.
                    NSApp.activate()
                    choosing = true
                }
            }

            if folders.folders.isEmpty {
                Text("Watch a folder, such as a project's .ferry, and its markdown appears on your iPhone or iPad.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                List(folders.folders) { folder in
                    row(folder)
                }
                .listStyle(.inset)
                .frame(height: ServerLayout.foldersHeight)
            }

            if let status = folders.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(ServerLayout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { folders.checkLocations() }
        .fileImporter(
            isPresented: $choosing,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                folders.watch(urls)
            case .failure:
                folders.importerFailed()
            }
        }
        // `.ferry` is hidden, and the panel would not show it.
        .fileDialogBrowserOptions([.includeHiddenFiles])
        .fileDialogConfirmationLabel("Watch")
    }

    private func row(_ folder: WatchedFolder) -> some View {
        HStack(alignment: .center, spacing: ServerLayout.rowSpacing) {
            VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                Text(folder.name)
                    .lineLimit(1)
                Group {
                    Text(VendedFileRules.locationText(forPath: folder.path))
                        .truncationMode(.middle)
                    Text(folder.summary)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .help(folder.summary)
            Spacer(minLength: ServerLayout.rowSpacing)
            Button {
                folders.reveal(folder.id)
            } label: {
                Image(systemName: "magnifyingglass.circle")
            }
            .buttonStyle(.borderless)
            .disabled(folder.phase == .unavailable)
            .accessibilityLabel("Reveal \(folder.name) in Finder")
            .help("Reveal in Finder")
            Button {
                folders.stop(folder.id)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Stop watching \(folder.name)")
            .help("Stop Watching")
        }
        .contextMenu {
            Button("Reveal in Finder") { folders.reveal(folder.id) }
                .disabled(folder.phase == .unavailable)
            Button("Stop Watching") { folders.stop(folder.id) }
        }
    }
}

#Preview {
    ServerFoldersView(folders: ServerFolders(registry: VendedDocumentRegistry(), store: nil))
        .frame(width: ServerLayout.width)
}
