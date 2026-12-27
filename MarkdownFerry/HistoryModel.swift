import Foundation
import Observation
import UIKit
import FerryKit

/// The history screen: which computer is showing, and the saved names.
///
/// The filter is not written. The file is names, computers, and dates.
@MainActor
@Observable
final class HistoryModel {
    private(set) var history = OpenHistory()
    /// Nil is every computer. Not stored.
    private(set) var filter: String?

    @ObservationIgnored private let store: OpenHistoryStore

    init(store: OpenHistoryStore) {
        self.store = store
        history = (try? store.load()) ?? OpenHistory()
    }

    /// "On This iPad" on iPad. Every other idiom this app runs on is "On This iPhone".
    nonisolated static func computerName(on idiom: UIUserInterfaceIdiom) -> String {
        switch idiom {
        case .pad:
            "On This iPad"
        default:
            "On This iPhone"
        }
    }

    var isEmpty: Bool { history.isEmpty }

    var computerNames: [String] { history.computerNames }

    /// Nil when every computer is showing, including when the chosen one is gone.
    var appliedFilter: String? { history.activeFilter(filter) }

    var sections: [OpenHistorySection] {
        history.sections(computerName: appliedFilter)
    }

    func record(fileName: String, computerName: String, at openedAt: Date = .now) {
        apply { $0.record(fileName: fileName, computerName: computerName, openedAt: openedAt) }
    }

    func delete(computerName: String, fileName: String) {
        apply { $0.delete(computerName: computerName, fileName: fileName) }
    }

    func delete(_ entries: [OpenHistoryEntry]) {
        guard !entries.isEmpty else { return }
        apply { history in
            for entry in entries {
                history.delete(computerName: entry.computerName, fileName: entry.fileName)
            }
        }
    }

    func clear() {
        apply { $0.clear() }
    }

    /// An unknown computer becomes all computers. This is not written.
    func setFilter(_ computerName: String?) {
        filter = history.activeFilter(computerName)
    }

    private func apply(_ change: (inout OpenHistory) -> Void) {
        var updated = history
        change(&updated)
        history = updated
        filter = history.activeFilter(filter)
        persist()
    }

    /// Opening a document does not depend on this write. A failure keeps the names
    /// in memory until this process ends.
    private func persist() {
        try? store.save(history)
    }
}
