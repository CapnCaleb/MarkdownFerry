import Foundation
import SwiftUI
import FerryKit

/// Names of documents that were opened, grouped by the computer they came from.
///
/// A row is not a control. The document is not stored, so the row cannot open it.
struct HistoryView: View {
    var model: HistoryModel
    var openFile: () -> Void

    @State private var confirmingClear = false

    var body: some View {
        NavigationStack {
            Group {
                if model.isEmpty {
                    ContentUnavailableView(
                        "No Documents Opened Yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Names of documents you open appear here.")
                    )
                } else {
                    historyList
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    filterMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    moreMenu
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: openFile) {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Open File")
                }
            }
            .confirmationDialog(
                "Clear History?",
                isPresented: $confirmingClear,
                titleVisibility: .visible
            ) {
                Button("Clear History", role: .destructive) {
                    model.clear()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the names from this device. It does not delete any documents.")
            }
        }
    }

    private var historyList: some View {
        List {
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.entries) { entry in
                        HistoryNameRow(entry: entry)
                    }
                    .onDelete { offsets in
                        model.delete(offsets.map { section.entries[$0] })
                    }
                } header: {
                    Text(section.computerName)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var filterMenu: some View {
        Menu {
            Picker("Computer", selection: filterSelection) {
                Text("All Computers").tag(Optional<String>.none)
                ForEach(model.computerNames, id: \.self) { name in
                    Text(name).tag(Optional(name))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: filterSymbol)
        }
        .accessibilityLabel("Filter")
        .accessibilityValue(model.appliedFilter ?? "All Computers")
    }

    private var moreMenu: some View {
        Menu {
            Button("Clear History", role: .destructive) {
                confirmingClear = true
            }
            .disabled(model.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More")
    }

    private var filterSymbol: String {
        if model.appliedFilter == nil {
            "line.3.horizontal.decrease.circle"
        } else {
            "line.3.horizontal.decrease.circle.fill"
        }
    }

    private var filterSelection: Binding<String?> {
        Binding(
            get: { model.filter },
            set: { model.setFilter($0) }
        )
    }
}

/// The file name, and when it was last opened. The date string does not update on its own.
private struct HistoryNameRow: View {
    var entry: OpenHistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: ViewerLayout.captionSpacing) {
            Text(entry.fileName)
            Text(entry.openedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HistoryView(model: ViewerSession(browsing: false, pairing: nil).history, openFile: {})
}
