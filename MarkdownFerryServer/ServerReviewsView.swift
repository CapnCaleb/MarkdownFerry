import AppKit
import FerryKit
import SwiftUI
import UniformTypeIdentifiers

/// The reviews folder and the reviews received. Each row drags out as a markdown file and has the same choices in its menu.
struct ServerReviewsView: View {
    var reviews: ServerReviews
    @Environment(\.appearsActive) private var appearsActive
    @State private var exporting: ReceivedReview?

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
            Text("Reviews")
                .font(.headline)

            folder

            if reviews.received.isEmpty {
                if case .available = reviews.folder.state {
                    Text("Reviews sent from your iPhone or iPad appear here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                List(reviews.received) { review in
                    row(review)
                }
                .listStyle(.inset)
                .frame(height: ServerLayout.reviewsHeight)
            }

            if let status = reviews.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(ServerLayout.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { reviews.folder.check() }
        .onChange(of: appearsActive) {
            if appearsActive {
                reviews.folder.check()
            }
        }
        .fileExporter(
            isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
            item: exporting?.dragged,
            contentTypes: [.markdown],
            defaultFilename: exporting?.fileName,
            onCompletion: { reviews.finishedExport($0) }
        )
        .fileDialogDefaultDirectory(.desktopDirectory)
    }

    @ViewBuilder
    private var folder: some View {
        switch reviews.folder.state {
        case .notChosen:
            warning(
                "No Reviews Folder",
                detail: "Reviews from your devices can't be saved until you choose a folder."
            )
        case .unavailable(let name, let path):
            warning(
                "“\(name)” Not Found",
                detail: "Reviews from your devices can't be saved until you choose a folder, or this one is back."
            )
            .help(VendedFileRules.locationText(forPath: path))
        case .available(let name, let path):
            HStack(spacing: ServerLayout.rowSpacing) {
                Image(systemName: "folder")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                    Text(name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(VendedFileRules.locationText(forPath: path))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Reviews are saved in \(name), \(path)")
                .help(path)
                Spacer(minLength: ServerLayout.rowSpacing)
                Button {
                    reviews.revealFolder()
                } label: {
                    Image(systemName: "magnifyingglass.circle")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Reveal \(name) in Finder")
                .help("Reveal in Finder")
                Button("Change…", action: chooseFolder)
            }
            .contextMenu {
                Button("Reveal in Finder") { reviews.revealFolder() }
                Button("Change…", action: chooseFolder)
            }
        }
    }

    private func warning(_ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: ServerLayout.rowSpacing) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title2)
                .accessibilityLabel("Warning")
            VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
                VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                    Text(title)
                        .fontWeight(.semibold)
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Choose Folder…", action: chooseFolder)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(ServerLayout.sectionSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(ServerLayout.warningTint), in: .rect(cornerRadius: ServerLayout.rowSpacing))
    }

    private func chooseFolder() {
        Task {
            guard let url = await ReviewsFolderPanel.choose(startingAt: reviews.folder.panelDirectory) else { return }
            await reviews.choose(url)
        }
    }

    private func row(_ review: ReceivedReview) -> some View {
        HStack(alignment: .center, spacing: ServerLayout.rowSpacing) {
            VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                Text(review.fileName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Group {
                    Text("\(review.documentName) from \(review.deviceName)")
                        .truncationMode(.middle)
                    Text(review.receivedAt.formatted(date: .abbreviated, time: .shortened))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: ServerLayout.rowSpacing)
            Menu {
                actions(review)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Actions for \(review.fileName)")
        }
        .contentShape(.rect)
        .help("Drag this to Finder or another app")
        .draggable(review.dragged)
        // The saved review is the record of what arrived, so a drag copies it and never moves it.
        .dragConfiguration(DragConfiguration(allowMove: false))
        .contextMenu {
            actions(review)
        }
    }

    @ViewBuilder
    private func actions(_ review: ReceivedReview) -> some View {
        Button("Save to Downloads") {
            Task { await reviews.saveToDownloads(review) }
        }
        Button("Save to Desktop…") {
            guard reviews.isAvailable(review) else { return }
            // A menu bar app is not the active app, so the panel would open behind other windows.
            NSApp.activate()
            exporting = review
        }
        Button("Reveal in Finder") {
            guard reviews.isAvailable(review) else { return }
            NSWorkspace.shared.activateFileViewerSelecting([review.file])
        }
        Divider()
        Button("Remove from List") {
            reviews.remove(review.id)
        }
    }
}

#Preview {
    ServerReviewsView(reviews: ServerReviews(folder: ServerReviewsFolder(store: nil)))
        .frame(width: ServerLayout.width)
}
