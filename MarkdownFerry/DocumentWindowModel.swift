import FerryKit
import Foundation
import Observation
import Synchronization

/// A way for one window to fetch and hear about one document, and to send its review back.
///
/// The production channel is the Mac's library. Tests pass their own.
@MainActor
protocol DocumentChannel: AnyObject {
    var macName: String { get }
    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody
    func send(_ review: Review) async throws(FerryClientError)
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
    /// This window's clips and notes. Another window on the same document has its own.
    let review: ReviewModel
    private(set) var phase: Phase
    private(set) var title = "Document"
    private(set) var text: String?
    private(set) var updateAvailable = false
    private(set) var removed = false
    private(set) var reloadFailed = false
    private(set) var failureMessage = "The document could not be opened."
    /// Copied once when this document opens. It is not read from the saved preference again.
    /// A theme chosen in this document stays. Later picks in other documents do not change it.
    private(set) var themeID: ReadingTheme
    var theme: DocumentTheme { themeID.documentTheme }

    @ObservationIgnored private let documentID: DocumentID?
    @ObservationIgnored private let channel: (any DocumentChannel)?
    @ObservationIgnored private let preference: ReadingThemePreference
    /// Removes the notice handler from `deinit`, which is not on the main actor.
    nonisolated private let noticeCancel = NoticeCancel()
    @ObservationIgnored private var hash: ContentHash?
    @ObservationIgnored private var pendingHash: ContentHash?
    @ObservationIgnored private var subscription: NoticeSubscription?
    @ObservationIgnored private var didStart = false

    init(
        windowID: DocumentWindowID?,
        documentID: DocumentID?,
        channel: (any DocumentChannel)?,
        review: ReviewModel? = nil,
        preference: ReadingThemePreference = .standard
    ) {
        self.windowID = windowID
        self.review = review ?? ReviewModel(channel: channel)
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
        review: ReviewModel? = nil,
        preference: ReadingThemePreference
    ) {
        self.windowID = windowID
        self.review = review ?? ReviewModel(channel: nil)
        self.documentID = nil
        self.channel = nil
        self.preference = preference
        self.themeID = preference.identifier
        self.title = title
        self.text = markdown
        self.phase = .ready
    }

    /// Changes this document and remembers the identifier for the next document opened on this device.
    func selectTheme(_ theme: ReadingTheme) {
        themeID = theme
        preference.identifier = theme
    }

    /// The document as it is on screen. Nil until there is text.
    var reviewed: ReviewedDocument? {
        text.map { ReviewedDocument(name: title, contentHash: ContentHash(of: $0)) }
    }

    func clip(_ quotes: [ReviewQuote]) {
        guard let reviewed else { return }
        review.clip(quotes, from: reviewed)
    }

    func loadIfNeeded() {
        guard !didStart else { return }
        didStart = true
        beginLoad()
    }

    func retryLoad() {
        guard phase == .failed else { return }
        phase = .loading
        text = nil
        didStart = true
        beginLoad()
    }

    deinit {
        noticeCancel.cancel()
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

    private func beginLoad() {
        guard phase == .loading, let documentID, let channel else {
            if phase == .loading {
                phase = .gone
                text = nil
            }
            return
        }
        if subscription == nil {
            let subscription = channel.watchNotices { [weak self] notice in
                self?.receive(notice)
            }
            self.subscription = subscription
            noticeCancel.store(subscription.cancel)
        }
        Task { [weak self] in
            do {
                let body = try await channel.fetch(documentID)
                self?.applyLoaded(body)
            } catch let error as FerryClientError {
                self?.applyFailed(error)
            } catch {
                self?.applyFailed(.connectionFailed)
            }
        }
    }

    private func applyLoaded(_ body: DocumentBody) {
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
        pendingHash = nil
    }

    private func applyFailed(_ error: FerryClientError) {
        text = nil
        phase = .failed
        failureMessage = Self.message(for: error)
    }

    private func receive(_ notice: FerryDocumentNotice) {
        switch notice {
        case .changed(let listing):
            guard listing.id == documentID else { return }
            guard phase == .ready else {
                pendingHash = listing.contentHash
                return
            }
            updateAvailable = listing.contentHash != hash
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
        case .connectionClosed, .connectionFailed:
            "MarkdownFerry Server isn't reachable. Start it on your Mac, and make sure both devices are on the same network."
        default:
            "The document could not be opened."
        }
    }
}

/// Unregisters a notice handler after the window is released.
///
/// `deinit` is not on the main actor, so the handler is removed on the main queue.
nonisolated private final class NoticeCancel: @unchecked Sendable {
    private let stored = Mutex<(@MainActor () -> Void)?>(nil)

    func store(_ body: @escaping @MainActor () -> Void) {
        stored.withLock { $0 = body }
    }

    func cancel() {
        let body = stored.withLock { current -> (@MainActor () -> Void)? in
            let body = current
            current = nil
            return body
        }
        guard let body else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated(body)
        }
    }
}
