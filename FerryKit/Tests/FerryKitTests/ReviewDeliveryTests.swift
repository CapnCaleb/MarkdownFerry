import Foundation
import Network
import Synchronization
import Testing
@testable import FerryKit

private let sample = Review(
    id: ReviewID(),
    documentName: "Hello.md",
    macName: "Office Mac",
    contentHash: ContentHash(of: "hello"),
    createdAt: Date(timeIntervalSince1970: 1_700_000_000.25),
    items: [
        ReviewItem(
            quotes: [.prose("café"), .code("let a = 1", language: "swift"), .code("x", language: nil)],
            note: "Why?",
            contentHash: ContentHash(of: "hello")
        ),
        ReviewItem(note: "Only a note"),
    ]
)

@Test func reviewMessagesRoundTrip() throws {
    let local = Review(
        id: ReviewID(),
        documentName: "Local.md",
        macName: nil,
        contentHash: ContentHash(of: ""),
        createdAt: Date(timeIntervalSince1970: 0),
        items: []
    )
    for message in [.review(sample), .review(local), .reviewReceived(id: sample.id), .error(.reviewNotSaved), .error(.noReviewsFolder)] as [FerryMessage] {
        #expect(try FerryMessageCodec.decode(FerryMessageCodec.encode(message)) == message)
    }
    let id = ReviewID(rawValue: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
    let receipt = try FerryMessageCodec.encode(.reviewReceived(id: id))
    #expect(String(decoding: receipt, as: UTF8.self) == #"{"id":"11111111-1111-1111-1111-111111111111","kind":"reviewReceived"}"#)
}

/// The version stays 3, so a viewer that does not know the detail has to find the reason it does know.
@Test func aMissingFolderIsADetailOfTheReasonOlderViewersKnow() throws {
    let message = try FerryMessageCodec.encode(.error(.noReviewsFolder))
    #expect(String(decoding: message, as: UTF8.self) == #"{"detail":"noReviewsFolder","kind":"error","reason":"reviewNotSaved"}"#)
    let plain = try FerryMessageCodec.encode(.error(.reviewNotSaved))
    #expect(String(decoding: plain, as: UTF8.self) == #"{"kind":"error","reason":"reviewNotSaved"}"#)
    for detail in [#""later""#, #""notFound""#, "7", "null"] {
        let json = #"{"kind":"error","reason":"reviewNotSaved","detail":\#(detail)}"#
        #expect(try FerryMessageCodec.decode(Data(json.utf8)) == .error(.reviewNotSaved))
    }
}

@Test func aReviewWithoutItsFieldsIsMalformed() {
    for json in [#"{"kind":"review"}"#, #"{"kind":"review","review":{"items":[]}}"#, #"{"kind":"reviewReceived"}"#] {
        #expect(throws: FerryProtocolError.malformedMessage) {
            try FerryMessageCodec.decode(Data(json.utf8))
        }
    }
}

@Test func aReviewOverTheFrameLimitIsRefused() {
    let huge = Review(
        id: ReviewID(),
        documentName: "Big.md",
        macName: nil,
        contentHash: ContentHash(of: ""),
        createdAt: Date(),
        items: [ReviewItem(note: String(repeating: "a", count: FerryFrame.maximumPayloadBytes))]
    )
    #expect(throws: FerryProtocolError.frameTooLarge) {
        try FerryMessageCodec.encode(.review(huge))
    }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aReviewIsRefusedBeforeHelloAndWhenItIsEmpty() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let kept = KeptReviews()
    server.onReview = kept.keep
    let link = try await ReviewLink.plain()
    defer { link.cancel(server) }
    server.serve(link.accepted, peer: FerryDeviceID())
    let client = FerryConnection(accepted: link.outgoing)
    let inbox = Inbox(connection: client)
    try await client.send(.review(sample))
    #expect(try await inbox.next(within: TestTiming.message) == .error(.malformedMessage))
    try await client.send(.hello())
    let empty = Review(
        id: ReviewID(), documentName: "a", macName: nil, contentHash: sample.contentHash, createdAt: Date(), items: []
    )
    try await client.send(.review(empty))
    #expect(try await inbox.next(within: TestTiming.message) == .error(.malformedMessage))
    #expect(kept.reviews.isEmpty)
    try await client.send(.review(sample))
    #expect(try await inbox.next(within: TestTiming.message) == .reviewReceived(id: sample.id))
    #expect(kept.reviews == [sample])
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func clientLearnsWhetherTheReviewWasSaved() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let link = try await ReviewLink.plain()
    defer { link.cancel(server) }
    let peer = FerryDeviceID()
    server.serve(link.accepted, peer: peer)
    let client = FerryDocumentClient(connection: link.outgoing, deviceName: "iPhone")
    defer { client.close() }
    try await client.start()

    await #expect(throws: FerryClientError.reviewNotSaved) { try await client.send(sample) }
    server.onReview = { _, _ in .noFolder }
    await #expect(throws: FerryClientError.noReviewsFolder) { try await client.send(sample) }
    let kept = KeptReviews()
    server.onReview = kept.keep
    try await client.send(sample)
    #expect(kept.reviews == [sample])
    #expect(kept.peers == [peer])
    // The connection still answers other requests.
    #expect(try await client.list().isEmpty)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aReviewThatIsNeverAnsweredFails() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let link = try await ReviewLink.plain()
    defer { link.cancel(server) }
    server.onReview = { _, _ in
        try? await Task.sleep(for: .seconds(5))
        return .saved
    }
    server.serve(link.accepted, peer: FerryDeviceID())
    let client = FerryDocumentClient(
        connection: link.outgoing,
        deviceName: "iPhone",
        reviewReplyLimit: .milliseconds(100)
    )
    try await client.start()
    await #expect(throws: FerryClientError.connectionFailed) { try await client.send(sample) }
    // A late answer must not reach the next request.
    await #expect(throws: FerryClientError.connectionFailed) { try await client.send(sample) }
}

/// Version 1 has no review message. An older peer has to be refused at hello, not in the middle of a review.
@Test(.timeLimit(.minutes(1)))
@MainActor
func anOlderPeerIsRefusedAtHello() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let link = try await ReviewLink.plain()
    defer { link.cancel(server) }
    server.serve(link.accepted, peer: FerryDeviceID())
    let old = FerryConnection(accepted: link.outgoing)
    let inbox = Inbox(connection: old)
    try await old.send(.hello(protocolVersion: 1, deviceName: "Old iPhone"))
    #expect(try await inbox.next(within: TestTiming.message) == .error(.unsupportedVersion))
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func anOlderMacIsReportedAsAnotherVersion() async throws {
    let link = try await ReviewLink.plain()
    defer { link.cancel(nil) }
    let oldMac = FerryConnection(accepted: link.accepted)
    let answering = Task {
        var incoming = oldMac.messages.makeAsyncIterator()
        _ = try await incoming.next()
        try await oldMac.send(.error(.unsupportedVersion))
    }
    let client = FerryDocumentClient(connection: link.outgoing, deviceName: "iPhone")
    defer { client.close() }
    await #expect(throws: FerryClientError.unsupportedVersion) { try await client.start() }
    try await answering.value
}

/// The link pairs, loses its connection, and opens it again by itself to deliver the review.
@Test(.timeLimit(.minutes(1)))
@MainActor
func aPairedLinkReconnectsToSendAndAnUnpairedOneCannot() async throws {
    let macPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let viewerPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    let kept = KeptReviews()
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    server.onReview = kept.keep
    defer { server.disconnectAll() }

    let first = try await PairingListener.listen(pairing: macPairing, passcode: passcode, server: server)
    let link = FerryMacLink(
        macID: macPairing.localDeviceID, endpoint: first.endpoint, pairing: viewerPairing, deviceName: "iPhone"
    )
    await link.pair(passcode)
    #expect(link.state == .connected)
    first.cancel()

    // The listener copies its keys when it starts, so a new one is needed for the stored key.
    let second = try await PairingListener.listen(pairing: macPairing, passcode: .generate(), server: server)
    defer { second.cancel() }
    link.noteAdvertised(DiscoveredMac(deviceID: macPairing.localDeviceID, name: "Mac", endpoint: second.endpoint))
    server.disconnectAll()
    try await link.send(sample)
    #expect(kept.reviews == [sample])
    #expect(kept.peers == [viewerPairing.localDeviceID])
    #expect(link.state == .connected)

    link.unpair()
    await #expect(throws: FerryClientError.notPaired) { try await link.send(sample) }

    // A key the Mac never issued does not get through TLS, even after a good connection to the same
    // listener. A resumed TLS session would have let it in.
    let strangerStore = MemoryPairingKeyStore()
    let stranger = try FerryPairing(store: strangerStore)
    try strangerStore.set(
        Data(repeating: 7, count: 32),
        for: "peer.\(macPairing.localDeviceID.rawValue.uuidString)"
    )
    let intruder = FerryMacLink(
        macID: macPairing.localDeviceID, endpoint: second.endpoint, pairing: stranger, deviceName: "Stranger"
    )
    await #expect(throws: FerryClientError.connectionFailed) { try await intruder.send(sample) }
    #expect(kept.reviews.count == 1)
}

@MainActor
private final class KeptReviews {
    private(set) var reviews: [Review] = []
    private(set) var peers: [FerryDeviceID] = []

    func keep(_ peer: FerryDeviceID, _ review: Review) async -> ReviewReceipt {
        peers.append(peer)
        reviews.append(review)
        return .saved
    }
}

private func loopback(_ parameters: NWParameters) -> NWParameters {
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}

/// A loopback listener that hands every accepted connection to a closure.
private final class ReviewListener: Sendable {
    let listener: NWListener
    let port: NWEndpoint.Port

    init(_ parameters: NWParameters, onConnection: @escaping @Sendable (NWConnection) -> Void) async throws {
        let listener = try NWListener(using: loopback(parameters), on: .any)
        let ready = Gate<NWEndpoint.Port>()
        listener.stateUpdateHandler = { state in
            if case .ready = state, let port = listener.port { ready.succeed(port) }
            if case .failed(let error) = state { ready.fail(error) }
        }
        listener.newConnectionHandler = onConnection
        listener.start(queue: DispatchQueue(label: "ferry.test.review"))
        self.listener = listener
        port = try await ready.wait(within: TestTiming.ready)
    }
}

/// Two ends of one plain connection. Neither end has a reader yet.
private struct ReviewLink {
    let listener: ReviewListener
    let accepted: NWConnection
    let outgoing: NWConnection

    static func plain() async throws -> ReviewLink {
        let gate = Gate<NWConnection>()
        let listener = try await ReviewListener(FerryTransport.parameters()) { gate.succeed($0) }
        let outgoing = NWConnection(
            host: "127.0.0.1", port: listener.port, using: loopback(FerryTransport.parameters())
        )
        outgoing.start(queue: DispatchQueue(label: "ferry.test.review.client"))
        return ReviewLink(listener: listener, accepted: try await gate.wait(within: TestTiming.ready), outgoing: outgoing)
    }

    @MainActor
    func cancel(_ server: FerryDocumentServer?) {
        server?.disconnectAll()
        outgoing.cancel()
        accepted.cancel()
        listener.listener.cancel()
    }
}

/// The Mac's listener: pairing first, then the document server on the same connection.
private struct PairingListener {
    let listener: ReviewListener
    var endpoint: NWEndpoint { .hostPort(host: "127.0.0.1", port: listener.port) }

    @MainActor
    static func listen(
        pairing: FerryPairing,
        passcode: PairingPasscode,
        server: FerryDocumentServer
    ) async throws -> PairingListener {
        PairingListener(listener: try await ReviewListener(try pairing.listenerParameters(passcode: passcode)) { connection in
            Task { @MainActor in
                guard let admission = try? await pairing.receive(connection) else { return }
                switch admission {
                case .paired(let peer), .trusted(let peer):
                    server.serve(connection, peer: peer)
                }
            }
        })
    }

    func cancel() {
        listener.listener.cancel()
    }
}
