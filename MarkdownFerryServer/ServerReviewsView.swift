import AppKit
import FerryKit
import SwiftUI
import UniformTypeIdentifiers

/// Received reviews. Each row drags out as a markdown file and has the same choices in its menu.
struct ServerReviewsView: View {
    var reviews: ServerReviews
    @State private var exporting: ReceivedReview?

    var body: some View {
        VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
            Text("Reviews")
                .font(.headline)

            if reviews.received.isEmpty {
                Text("Reviews sent from your iPhone or iPad appear here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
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
        .fileExporter(
            isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
            item: exporting?.dragged,
            contentTypes: [.markdown],
            defaultFilename: exporting?.fileName,
            onCompletion: { reviews.finishedExport($0) }
        )
        .fileDialogDefaultDirectory(.desktopDirectory)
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
    ServerReviewsView(reviews: ServerReviews())
        .frame(width: ServerLayout.width)
}
