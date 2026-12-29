import FerryKit
import SwiftUI

/// One document in a Mac's list: its name, when it changed, and the subfolder of a watched file.
struct DocumentRowLabel: View {
    let document: DocumentListing

    var body: some View {
        VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
            Text(document.displayName)
                .foregroundStyle(.primary)
            Group {
                switch document.origin {
                case .dropped:
                    Text(document.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                case .folder:
                    if let subfolder = document.origin.subfolder {
                        Text(subfolder)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    // Redrawn once a minute, on the minute, and only while the row is on screen.
                    TimelineView(.everyMinute) { _ in
                        Text(ModifiedText.relative(to: document.modifiedAt, now: .now))
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

/// How long ago a watched file was modified.
enum ModifiedText {
    private static let minute: TimeInterval = 60

    static func relative(to date: Date, now: Date, locale: Locale = .autoupdatingCurrent) -> String {
        guard now.timeIntervalSince(date) >= minute else { return "Just now" }
        return Date.AnchoredRelativeFormatStyle(anchor: date, presentation: .numeric, unitsStyle: .wide, locale: locale)
            .format(now)
    }
}
