import FerryKit
import Observation

/// A way for one window to fetch and hear about one document.
///
/// The production channel is the Mac's library. Tests pass their own.
@MainActor
protocol DocumentChannel: AnyObject {
    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody
    func watchNotices(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> NoticeSubscription
}

/// Cancels a notice watch. The window holds this for as long as it is open.
struct NoticeSubscription {
    let cancel: @MainActor () -> Void
}

/// The text of one open document. It lives in this object and nowhere else.
///
/// A restored window has no channel, so it has no text. A file opened on this device is
/// already in memory and has no channel either. A change notice never replaces the text.
/// The reader reloads a served document when they ask.
@MainActor
@Observable
final class DocumentWindowModel {
    enum Phase: Equatable {
        case loading
        case ready
        case gone
        case failed
    }

    let windowID: DocumentWindowID?
    private(set) var phase: Phase
    private(set) var title = "Document"
    private(set) var text: String?
    private(set) var updateAvailable = false
    private(set) var removed = false
    private(set) var reloadFailed = false
    private(set) var failureMessage = "The document could not be opened."
    /// Captured when the window is created. Later picks in other windows do not change it.
    private(set) var themeID: ReadingTheme
    var theme: DocumentTheme { themeID.documentTheme }

    @ObservationIgnored private let documentID: DocumentID?
    @ObservationIgnored private let channel: (any DocumentChannel)?
    @ObservationIgnored private let preference: ReadingThemePreference
    @ObservationIgnored private var hash: ContentHash?
    @ObservationIgnored private var pendingHash: ContentHash?
    @ObservationIgnored private var subscription: NoticeSubscription?
    @ObservationIgnored private var didStart = false

    init(
        windowID: DocumentWindowID?,
        documentID: DocumentID?,
        channel: (any DocumentChannel)?,
        preference: ReadingThemePreference = .standard
    ) {
        self.windowID = windowID
        self.documentID = documentID
        self.channel = channel
        self.preference = preference
        themeID = preference.identifier
        if documentID == nil || channel == nil {
            phase = .gone
        } else {
            phase = .loading
        }
    }

    /// A window the system brought back, or one this process does not know.
    /// The text is still absent. Chrome uses whatever theme was saved last.
    static func restored(preference: ReadingThemePreference = .standard) -> DocumentWindowModel {
        DocumentWindowModel(windowID: nil, documentID: nil, channel: nil, preference: preference)
    }

    /// A file already read into this process. There is nothing to fetch and nothing to reload.
    init(
        windowID: DocumentWindowID,
        title: String,
        markdown: String,
        preference: ReadingThemePreference
    ) {
        self.windowID = windowID
        self.documentID = nil
        self.channel = nil
        self.preference = preference
        self.themeID = preference.identifier
        self.title = title
        self.text = markdown
        self.phase = .ready
    }

    /// Changes this window and remembers the identifier for the next document opened on this device.
    func selectTheme(_ theme: ReadingTheme) {
        themeID = theme
        preference.identifier = theme
    }

    func loadIfNeeded() {
        guard !didStart else { return }
        didStart = true
        Task { [weak self] in
            await self?.performLoad()
        }
    }

    func retryLoad() {
        guard phase == .failed else { return }
        phase = .loading
        text = nil
        didStart = true
        Task { [weak self] in
            await self?.performLoad()
        }
    }

    func reload() async {
        guard phase == .ready, !removed, let documentID, let channel else { return }
        do {
            let body = try await channel.fetch(documentID)
            text = body.markdown
            title = body.displayName
            hash = body.contentHash
            updateAvailable = false
            reloadFailed = false
        } catch {
            reloadFailed = true
        }
    }

    private func performLoad() async {
        guard phase == .loading, let documentID, let channel else {
            if phase == .loading {
                phase = .gone
                text = nil
            }
            return
        }
        if subscription == nil {
            subscription = channel.watchNotices { [weak self] notice in
                self?.receive(notice)
            }
        }
        do {
            let body = try await channel.fetch(documentID)
            text = body.markdown
            title = body.displayName
            hash = body.contentHash
            phase = .ready
            reloadFailed = false
            if let pendingHash, pendingHash != body.contentHash {
                updateAvailable = true
            } else {
                updateAvailable = false
            }
            self.pendingHash = nil
        } catch {
            text = nil
            phase = .failed
            failureMessage = Self.message(for: error)
        }
    }

    private func receive(_ notice: FerryDocumentNotice) {
        switch notice {
        case .changed(let id, let contentHash):
            guard id == documentID else { return }
            guard phase == .ready else {
                pendingHash = contentHash
                return
            }
            updateAvailable = contentHash != hash
        case .removed(let id):
            guard id == documentID else { return }
            removed = true
            updateAvailable = false
        case .added:
            break
        }
    }

    private static func message(for error: FerryClientError) -> String {
        switch error {
        case .notFound:
            "The Mac doesn't have this document."
        case .frameTooLarge:
            "The document is too large."
        case .unsupportedVersion:
            "This Mac speaks a different version."
        default:
            "The document could not be opened."
        }
    }
}
