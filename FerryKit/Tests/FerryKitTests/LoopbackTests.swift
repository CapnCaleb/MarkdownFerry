import Foundation
import Testing
@testable import FerryKit

@Test(.timeLimit(.minutes(1)))
func loopbackListsAndFetches() async throws {
    let pair = try await InProcessPair.make()
    defer { pair.cancel() }

    let id = DocumentID(rawValue: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
    let missing = DocumentID(rawValue: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!)
    let markdown = "# Ferry\n\nHello café"
    let body = DocumentBody(id: id, displayName: "Ferry.md", markdown: markdown)
    let listing = DocumentListing(
        id: id,
        displayName: body.displayName,
        contentHash: body.contentHash,
        modifiedAt: Date(timeIntervalSince1970: 1_767_225_600.125)
    )
    let edited = DocumentListing(
        id: id,
        displayName: body.displayName,
        contentHash: ContentHash(of: "updated"),
        modifiedAt: Date(timeIntervalSince1970: 1_767_225_700)
    )

    pair.client.start()
    pair.server.start()

    let server = Task {
        var incoming = pair.server.messages.makeAsyncIterator()
        let hello = try #require(try await incoming.next())
        guard case .hello(let version, _) = hello else {
            Issue.record("Expected hello, got \(hello)")
            return
        }
        try FerryProtocol.accept(version: version)

        let listRequest = try #require(try await incoming.next())
        #expect(listRequest == .listDocuments)
        try await pair.server.send(.documentList([listing]))

        let fetch = try #require(try await incoming.next())
        #expect(fetch == .fetchDocument(id: id))
        try await pair.server.send(.document(body))

        let fetchMissing = try #require(try await incoming.next())
        #expect(fetchMissing == .fetchDocument(id: missing))
        try await pair.server.send(.error(.notFound))

        try await pair.server.send(.documentChanged(edited))
        try await pair.server.send(.documentRemoved(id: id))
    }

    try await pair.client.send(.hello())
    try await pair.client.send(.listDocuments)

    var client = pair.client.messages.makeAsyncIterator()
    let listed = try #require(try await client.next())
    #expect(listed == .documentList([listing]))

    try await pair.client.send(.fetchDocument(id: id))
    let fetched = try #require(try await client.next())
    #expect(fetched == .document(body))
    if case .document(let fetchedBody) = fetched {
        #expect(fetchedBody.markdown == markdown)
        #expect(fetchedBody.contentHash == ContentHash(of: fetchedBody.markdown))
    }

    try await pair.client.send(.fetchDocument(id: missing))
    let missingReply = try #require(try await client.next())
    #expect(missingReply == .error(.notFound))

    let changed = try #require(try await client.next())
    #expect(changed == .documentChanged(edited))
    let removed = try #require(try await client.next())
    #expect(removed == .documentRemoved(id: id))

    try await server.value
}
