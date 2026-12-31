import Foundation
import Network
import Synchronization

/// A document the Mac started vending, or a change or removal, after the viewer said hello.
public enum FerryDocumentNotice: Equatable, Sendable {
    case added(DocumentListing)
    case changed(DocumentListing)
    case removed(id: DocumentID)
}

/// Failures the viewer can act on while talking to one Mac.
public enum FerryClientError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidPasscode
    case notPaired
    case handshakeFailed
    /// The Mac answered and does not accept this device's key, or the passcode.
    case keyRejected
    case storeFailed
    case notFound
    case unsupportedVersion
    case malformedMessage
    case frameTooLarge
    case connectionClosed
    case connectionFailed
    /// The Mac that answered the passcode is not the Mac that was selected.
    case wrongMac
    /// The Mac received a review and could not save it.
    case reviewNotSaved
    /// The Mac has no folder to save a review in until someone there chooses one.
    case noReviewsFolder

    public var description: String {
        switch self {
        case .invalidPasscode:
            "The passcode is not \(PairingPasscode.digitCount) digits."
        case .notPaired:
            "This Mac is not paired."
        case .handshakeFailed:
            "The pairing handshake failed."
        case .keyRejected:
            "The Mac does not accept this device's key."
        case .storeFailed:
            "The pairing key could not be stored."
        case .notFound:
            "The document is not on the Mac."
        case .unsupportedVersion:
            "The Mac speaks a different protocol version."
        case .malformedMessage:
            "The Mac sent a message this viewer does not understand."
        case .frameTooLarge:
            "The document is too large to receive."
        case .connectionClosed:
            "The connection closed."
        case .connectionFailed:
            "The connection failed."
        case .wrongMac:
            "The paired Mac was not the Mac that was selected."
        case .reviewNotSaved:
            "The Mac could not save the review."
        case .noReviewsFolder:
            "The Mac has no reviews folder."
        }
    }

    init(_ error: FerryProtocolError) {
        switch error {
        case .connectionClosed:
            self = .connectionClosed
        case .connectionFailed:
            self = .connectionFailed
        case .frameTooLarge:
            self = .frameTooLarge
        case .malformedMessage:
            self = .malformedMessage
        case .unsupportedVersion:
            self = .unsupportedVersion
        }
    }

    init(_ error: FerryMessageError) {
        switch error {
        case .notFound:
            self = .notFound
        case .unsupportedVersion:
            self = .unsupportedVersion
        case .malformedMessage:
            self = .malformedMessage
        case .frameTooLarge:
            self = .frameTooLarge
        case .reviewNotSaved:
            self = .reviewNotSaved
        case .noReviewsFolder:
            self = .noReviewsFolder
        }
    }

    init(_ error: PairingError) {
        switch error {
        case .invalidPasscode:
            self = .invalidPasscode
        case .notPaired:
            self = .notPaired
        case .handshakeFailed:
            self = .handshakeFailed
        case .keyRejected:
            self = .keyRejected
        case .unreachable:
            self = .connectionFailed
        case .storeFailed, .storeDenied:
            self = .storeFailed
        }
    }
}

/// Speaks the document protocol as the viewer on one connection that is already up.
///
/// Pairing owns the handshake. This type sends hello, asks for the list and for one document,
/// delivers a review, and separates change notices from those replies. It does not keep the document text.
/// Listings are names and hashes only.
@MainActor
public final class FerryDocumentClient {
    /// Responses kept while no request is waiting. Notices are not queued here.
    private static let maximumQueuedResponses = 8
    /// How long a review waits for its answer. A Mac that went to sleep never sends one.
    public static let reviewReplyLimit: Duration = .seconds(15)

    public private(set) var listings: [DocumentListing] = []

    /// A notice that has already been applied to ``listings``.
    public var onNotice: (@MainActor (FerryDocumentNotice) -> Void)?

    /// The read loop ended. Not called after ``close()``.
    public var onClose: (@MainActor () -> Void)?

    private let deviceName: String
    private let reviewReplyLimit: Duration
    nonisolated private let ferry: FerryConnection
    /// Cancelled from `deinit`, which is not on the main actor.
    nonisolated private let reader = ReaderTask()
    private var started = false
    private var closed = false
    private var pending: Pending?
    private var inbox: [FerryMessage] = []
    private var terminal: FerryClientError?
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    /// `connection` is already paired or trusted, and this client is its only reader.
    public init(
        connection: NWConnection,
        deviceName: String,
        reviewReplyLimit: Duration = FerryDocumentClient.reviewReplyLimit
    ) {
        self.deviceName = deviceName
        self.reviewReplyLimit = reviewReplyLimit
        ferry = FerryConnection(accepted: connection)
    }

    /// Sends hello, then loads the list. Later notices update ``listings`` and ``onNotice``.
    ///
    /// The list is installed when it arrives, before this method resumes, so a notice that
    /// follows it on the wire is not overwritten.
    public func start() async throws(FerryClientError) {
        guard !started else { return }
        started = true
        ferry.start()
        let ferry = ferry
        reader.store(Task { [weak self] in
            var incoming = ferry.messages.makeAsyncIterator()
            do {
                while let message = try await incoming.next() {
                    if Task.isCancelled { return }
                    // `deliverIfOpen` returns before the next receive, so this task does not keep the client alive.
                    guard self?.deliverIfOpen(message) == true else { return }
                }
                self?.finish(.connectionClosed)
            } catch let error as FerryProtocolError {
                self?.finish(FerryClientError(error))
            } catch {
                self?.finish(.connectionFailed)
            }
        })
        await acquire()
        defer { release() }
        try await send(.hello(deviceName: deviceName))
        try await collectList()
    }

    /// Asks for the list again. The returned rows are ``listings`` after that reply and any notice that followed it.
    public func list() async throws(FerryClientError) -> [DocumentListing] {
        guard started, !closed else { throw .connectionClosed }
        await acquire()
        defer { release() }
        try await collectList()
        return listings
    }

    /// Reads `id` from the Mac. The text is returned and not stored.
    public func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        guard started, !closed else { throw .connectionClosed }
        await acquire()
        defer { release() }
        try await send(.fetchDocument(id: id))
        return try await waitForFetch(id)
    }

    /// Delivers `review` and returns once the Mac says it is saved.
    ///
    /// No answer within the limit closes the connection, because a late answer would be taken for the
    /// answer to the next request. Sending the same review again is safe: the Mac replaces it by id.
    public func send(_ review: Review) async throws(FerryClientError) {
        guard started, !closed else { throw .connectionClosed }
        let limit = reviewReplyLimit
        let watchdog = Task { [weak self] in
            guard (try? await Task.sleep(for: limit)) != nil else { return }
            self?.abandon()
        }
        defer { watchdog.cancel() }
        await acquire()
        defer { release() }
        if let terminal { throw terminal }
        try await send(FerryMessage.review(review))
        try await waitForReceipt(review.id)
    }

    private func abandon() {
        finish(.connectionFailed)
        reader.cancel()
        ferry.cancel()
    }

    public func close() {
        guard !closed else { return }
        closed = true
        if terminal == nil {
            terminal = .connectionClosed
        }
        failPending(.connectionClosed)
        reader.cancel()
        ferry.cancel()
    }

    deinit {
        reader.cancel()
        ferry.cancel()
    }

    private func collectList() async throws(FerryClientError) {
        try await send(.listDocuments)
        try await waitForList()
    }

    private func send(_ message: FerryMessage) async throws(FerryClientError) {
        do {
            try await ferry.send(message)
        } catch {
            // A Mac that refuses hello answers and hangs up, so the next write can fail before its answer is read.
            if case .error(let reason) = inbox.first { throw FerryClientError(reason) }
            throw FerryClientError(error)
        }
    }

    private func waitForList() async throws(FerryClientError) {
        if let terminal { throw terminal }
        if let matched = dequeue() {
            _ = try matched.listRows()
            return
        }
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if let terminal {
                    continuation.resume(throwing: terminal)
                    return
                }
                pending = .list(Reply(continuation))
            }
        } catch let error as FerryClientError {
            throw error
        } catch {
            throw .connectionFailed
        }
    }

    private func waitForFetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        if let terminal { throw terminal }
        if let matched = dequeue() {
            return try matched.body(for: id)
        }
        do {
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentBody, any Error>) in
                if let terminal {
                    continuation.resume(throwing: terminal)
                    return
                }
                pending = .fetch(id, Reply(continuation))
            }
        } catch let error as FerryClientError {
            throw error
        } catch {
            throw .connectionFailed
        }
    }

    private func waitForReceipt(_ id: ReviewID) async throws(FerryClientError) {
        if let terminal { throw terminal }
        if let matched = dequeue() {
            try matched.receipt(for: id)
            return
        }
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if let terminal {
                    continuation.resume(throwing: terminal)
                    return
                }
                pending = .review(id, Reply(continuation))
            }
        } catch let error as FerryClientError {
            throw error
        } catch {
            throw .connectionFailed
        }
    }

    /// Applies one message. Returns false when the client is already closed.
    private func deliverIfOpen(_ message: FerryMessage) -> Bool {
        guard !closed else { return false }
        deliver(message)
        return true
    }

    private func deliver(_ message: FerryMessage) {
        switch message {
        case .documentAdded(let listing):
            note(.added(listing))
        case .documentChanged(let listing):
            note(.changed(listing))
        case .documentRemoved(let id):
            note(.removed(id: id))
        case .documentList(let rows):
            listings = rows
            enqueueOrSatisfy(message)
        case .document, .error, .hello, .listDocuments, .fetchDocument, .review, .reviewReceived:
            enqueueOrSatisfy(message)
        }
    }

    private func enqueueOrSatisfy(_ message: FerryMessage) {
        guard inbox.count < Self.maximumQueuedResponses else {
            finish(.malformedMessage)
            ferry.cancel()
            return
        }
        if !satisfy(message) {
            inbox.append(message)
        }
    }

    private func note(_ notice: FerryDocumentNotice) {
        switch notice {
        case .added(let listing):
            if let index = listings.firstIndex(where: { $0.id == listing.id }) {
                listings[index] = listing
            } else {
                listings.append(listing)
            }
        case .changed(let listing):
            guard let index = listings.firstIndex(where: { $0.id == listing.id }) else { break }
            listings[index] = listing
        case .removed(let id):
            listings.removeAll { $0.id == id }
        }
        onNotice?(notice)
    }

    /// Gives `message` to the outstanding request. Returns false when nothing is waiting.
    private func satisfy(_ message: FerryMessage) -> Bool {
        guard let pending else { return false }
        switch (pending, message) {
        case (.list(let reply), .documentList):
            self.pending = nil
            reply.succeed(())
        case (.fetch(let id, let reply), .document(let body)) where body.id == id:
            self.pending = nil
            reply.succeed(body)
        case (.review(let id, let reply), .reviewReceived(let received)) where received == id:
            self.pending = nil
            reply.succeed(())
        case (_, .error(let reason)):
            self.pending = nil
            pending.fail(FerryClientError(reason))
        default:
            // Notices never reach here, so this is an answer to something that was not asked.
            self.pending = nil
            pending.fail(.malformedMessage)
        }
        return true
    }

    private func dequeue() -> FerryMessage? {
        guard !inbox.isEmpty else { return nil }
        return inbox.removeFirst()
    }

    private func finish(_ error: FerryClientError) {
        if terminal == nil {
            terminal = error
        }
        failPending(terminal ?? error)
        guard !closed else { return }
        onClose?()
    }

    private func failPending(_ error: FerryClientError) {
        let current = pending
        pending = nil
        current?.fail(error)
    }

    private func acquire() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            waiters.append(continuation)
        }
    }

    private func release() {
        if waiters.isEmpty {
            busy = false
            return
        }
        waiters.removeFirst().resume()
    }
}

extension FerryDocumentClient {
    fileprivate enum Pending {
        case list(Reply<Void>)
        case fetch(DocumentID, Reply<DocumentBody>)
        case review(ReviewID, Reply<Void>)

        func fail(_ error: FerryClientError) {
            switch self {
            case .list(let reply):
                reply.fail(error)
            case .fetch(_, let reply):
                reply.fail(error)
            case .review(_, let reply):
                reply.fail(error)
            }
        }
    }
}

extension FerryMessage {
    fileprivate func listRows() throws(FerryClientError) -> [DocumentListing] {
        switch self {
        case .documentList(let rows):
            return rows
        case .error(let reason):
            throw FerryClientError(reason)
        default:
            throw .malformedMessage
        }
    }

    fileprivate func receipt(for id: ReviewID) throws(FerryClientError) {
        switch self {
        case .reviewReceived(let received) where received == id:
            return
        case .error(let reason):
            throw FerryClientError(reason)
        default:
            throw .malformedMessage
        }
    }

    fileprivate func body(for id: DocumentID) throws(FerryClientError) -> DocumentBody {
        switch self {
        case .document(let body) where body.id == id:
            return body
        case .error(let reason):
            throw FerryClientError(reason)
        default:
            throw .malformedMessage
        }
    }
}

/// Cancel handle for the read loop. `deinit` runs off the main actor.
private final class ReaderTask: Sendable {
    private let task = Mutex<Task<Void, Never>?>(nil)

    func store(_ task: Task<Void, Never>) {
        let previous = self.task.withLock { stored -> Task<Void, Never>? in
            let previous = stored
            stored = task
            return previous
        }
        previous?.cancel()
    }

    func cancel() {
        let running = task.withLock { stored -> Task<Void, Never>? in
            let running = stored
            stored = nil
            return running
        }
        running?.cancel()
    }
}

/// Resumes one request once. The reader and a send failure can both try.
private final class Reply<Success: Sendable>: @unchecked Sendable {
    private let state = Mutex<CheckedContinuation<Success, any Error>?>(nil)

    init(_ continuation: CheckedContinuation<Success, any Error>) {
        state.withLock { $0 = continuation }
    }

    func succeed(_ value: Success) {
        take()?.resume(returning: value)
    }

    func fail(_ error: FerryClientError) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Success, any Error>? {
        state.withLock { stored in
            let continuation = stored
            stored = nil
            return continuation
        }
    }
}
